import AVFoundation
import AppKit
import Observation
import SwiftUI

// Where FluidAudio-based apps keep models; an entitlement grants read-only access to exactly this folder.
// pw_dir is the real home: the sandbox redirects every Foundation home API into the container.
let defaultModelsFolder = URL(
    fileURLWithPath: getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? "/"
).appending(path: "Library/Application Support/FluidAudio/Models")

@Observable
final class AppState {
    enum Status: Equatable {
        case idle, recording, transcribing
        case error(String)
    }

    let preferences = Preferences()
    private(set) var status = Status.idle {
        didSet { indicator.setVisible(status == .recording || status == .transcribing) }
    }
    private(set) var levels = [Float](repeating: 0, count: IndicatorView.ridge.count / 2 + 1)
    private(set) var modelsFolder = defaultModelsFolder
    private(set) var models: [Model] = []
    private(set) var activeModel: Model?
    private(set) var microphoneGranted = false
    private(set) var keyboardGranted = false
    var isCapturingShortcut = false {
        didSet { hotkeys.isPaused = isCapturingShortcut || isUpdating }
    }

    var isUpdating = false {
        didSet { hotkeys.isPaused = isCapturingShortcut || isUpdating }
    }

    @ObservationIgnored private var transcriber: (any Transcriber)?
    @ObservationIgnored private let recorder = AudioRecorder()
    @ObservationIgnored private lazy var hotkeys = HotkeyMonitor(preferences: preferences)
    @ObservationIgnored private lazy var indicator = IndicatorPanel(app: self)
    @ObservationIgnored private var onboarding: NSWindow?
    @ObservationIgnored private var scopedFolder: URL?
    @ObservationIgnored private var requestedModel: Model?
    @ObservationIgnored private var targetApp: pid_t?
    @ObservationIgnored private var recordingLimit: Task<Void, Never>?

    init() {
        // Windows cannot be created until NSApplication has finished launching.
        DispatchQueue.main.async { self.start() }
    }

    private func start() {
        recorder.onLevel = { level in
            self.levels.removeFirst()
            self.levels.append(level)
        }
        hotkeys.onPress = {
            switch self.status {
            case .transcribing: break
            case .recording: if self.preferences.mode == .toggle { self.finishRecording() }
            case .idle, .error: self.startRecording()
            }
        }
        hotkeys.onRelease = {
            if self.preferences.mode == .pushToTalk, self.status == .recording { self.finishRecording() }
        }
        openModelsFolder()
        refreshPermissions()
        if !microphoneGranted || !keyboardGranted { showOnboarding() }
        Task {
            // Keeps going after the window closes: a grant made later in System Settings must still be noticed.
            while onboarding?.isVisible == true || !keyboardGranted || !microphoneGranted {
                try? await Task.sleep(for: .seconds(1))
                refreshPermissions()
            }
        }
    }

    private func fail(_ message: String) {
        recordingLimit?.cancel()
        _ = try? recorder.stop()
        status = .error(message)
        NSSound.beep()
    }

    private func startRecording() {
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            fail("Microphone access is not granted.")
            return showOnboarding()
        }
        guard transcriber != nil else {
            return fail(
                preferences.selectedModel == nil
                    ? "No model. Add one in Settings › Models." : "The model is still loading.")
        }
        do {
            try recorder.start(deviceUID: preferences.inputDeviceUID)
            targetApp = NSWorkspace.shared.frontmostApplication?.processIdentifier
            levels = levels.map { _ in 0 }
            status = .recording
            // A missed key-up or a forgotten toggle must not keep the microphone open.
            recordingLimit = Task {
                if (try? await Task.sleep(for: .seconds(300))) != nil { finishRecording() }
            }
        } catch {
            fail(error.localizedDescription)
        }
    }

    private func finishRecording() {
        recordingLimit?.cancel()
        // Leaving .recording before the wait below makes a press during it a no-op.
        status = .transcribing
        let target = targetApp
        Task {
            do {
                // The audio tap delivers buffers of about 100 ms, so stopping on key release would clip the last word.
                if preferences.mode == .pushToTalk { try await Task.sleep(for: .milliseconds(150)) }
                guard status == .transcribing else { return }
                let samples = try recorder.stop()
                guard let transcriber else { return fail("The model changed while recording.") }
                guard Double(samples.count) >= 0.3 * AudioRecorder.sampleRate else { return status = .idle }
                let processor = PostProcessor(
                    removeFillers: preferences.removeFillers, replacements: preferences.replacements)
                let transcript = try await transcriber.transcribe(samples)
                // Five minutes of speech is a few thousand characters: more means the service is misbehaving.
                guard transcript.utf16.count <= 10_000 else { return fail("The transcript is too long, it was not typed.") }
                // Off the main thread, which also runs the keyboard tap: the filler regex is slow on long input.
                let text = await Task.detached { processor.process(transcript) }.value
                if !text.isEmpty {
                    // The trailing space keeps the next dictation from gluing onto this one.
                    try await TextInserter.type(text.hasSuffix("\n") ? text : text + " ", into: target)
                }
                if status == .transcribing { status = .idle }
            } catch {
                fail(error.localizedDescription)
            }
        }
    }

    func chooseModelsFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.showsHiddenFiles = true
        panel.directoryURL = modelsFolder
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            preferences.modelsFolderBookmark = try url.bookmarkData(
                options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess])
            openModelsFolder()
        } catch {
            fail(error.localizedDescription)
        }
    }

    func useDefaultModelsFolder() {
        preferences.modelsFolderBookmark = nil
        openModelsFolder()
    }

    private func openModelsFolder() {
        scopedFolder?.stopAccessingSecurityScopedResource()
        scopedFolder = nil
        modelsFolder = defaultModelsFolder
        var bookmarkLost = false
        if let bookmark = preferences.modelsFolderBookmark {
            var isStale = false
            if let url = try? URL(
                resolvingBookmarkData: bookmark, options: .withSecurityScope, bookmarkDataIsStale: &isStale),
                url.startAccessingSecurityScopedResource()
            {
                scopedFolder = url
                modelsFolder = url
                // Access is already granted, so a failed refresh of a stale bookmark is not an error.
                if isStale,
                    let fresh = try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess])
                {
                    preferences.modelsFolderBookmark = fresh
                }
            } else {
                preferences.modelsFolderBookmark = nil
                bookmarkLost = true
            }
        }
        rescanModels()
        if bookmarkLost { fail("The chosen models folder is no longer available. Using the default folder.") }
    }

    func rescanModels() {
        do {
            models = try Model.scan(modelsFolder)
        } catch {
            models = []
            fail(
                FileManager.default.fileExists(atPath: modelsFolder.path)
                    ? error.localizedDescription
                    : "The models folder does not exist yet. See Settings › Models for how to add a model.")
        }
        if !models.contains(where: { $0.name == preferences.selectedModel }) {
            preferences.selectedModel = models.first?.name
        }
        loadSelectedModel()
    }

    func loadSelectedModel() {
        let model = models.first { $0.name == preferences.selectedModel }
        // Rescan and the picker's onChange both land here for one selection: load it once.
        guard model != requestedModel else { return }
        requestedModel = model
        activeModel = nil
        transcriber = nil
        guard let model else { return }
        Task {
            do {
                let loaded = try await XPCTranscriber(model: model)
                guard requestedModel == model else { return }
                transcriber = loaded
                activeModel = model
                if case .error = status { status = .idle }
            } catch {
                guard requestedModel == model else { return }
                requestedModel = nil
                fail("\(model.name): \(error.localizedDescription)")
            }
        }
    }

    func refreshPermissions() {
        microphoneGranted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        keyboardGranted = hotkeys.start()
    }

    func requestMicrophone() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            // The system prompt deactivates this Dock-less app, so the window has to be brought back.
            Task {
                _ = await AVCaptureDevice.requestAccess(for: .audio)
                refreshPermissions()
                showOnboarding()
            }
        } else {
            openPrivacyPane("Privacy_Microphone")
        }
    }

    func requestKeyboard() {
        // In the sandbox the grant is the event-posting privilege, which System Settings lists under Accessibility.
        CGRequestPostEventAccess()
        openPrivacyPane("Privacy_Accessibility")
    }

    private func openPrivacyPane(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    func showOnboarding() {
        let window = onboarding ?? NSWindow(contentViewController: NSHostingController(rootView: OnboardingView(app: self)))
        window.title = "Super Mega Voice Setup"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        // Stays readable above System Settings while the user grants things there.
        window.level = .floating
        onboarding = window
        NSApp.activate(ignoringOtherApps: true)
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
    }

    func closeOnboarding() {
        onboarding?.close()
    }
}
