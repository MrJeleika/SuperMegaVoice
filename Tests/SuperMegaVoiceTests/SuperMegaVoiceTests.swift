import AVFoundation
import Foundation
import Testing

@testable import SuperMegaVoice
@testable import SuperMegaVoiceTranscriber
@testable import SuperMegaVoiceUpdater

@Test func postProcessingRemovesFillersAppliesReplacementsAndTrims() {
    let processor = PostProcessor(
        removeFillers: true,
        replacements: [Replacement(from: "гитхаб", to: "GitHub"), Replacement(from: "new line", to: "\n")])

    #expect(processor.process("  Um, I think, uh, we should hmm ship it.  ") == "I think, we should ship it.")
    #expect(processor.process("Эээ, я думаю, ммм, что это э-э работает") == "Я думаю, что это работает")
    #expect(processor.process("Залей это на Гитхаб, потом на гитхабе проверь") == "Залей это на GitHub, потом на гитхабе проверь")
    #expect(processor.process("first new line second") == "first \n second")
    #expect(processor.process("Uh-huh, the umbrella and the drum hum") == "Uh-huh, the umbrella and the drum hum")

    #expect(processor.process("Hello. Um, we should go.") == "Hello. We should go.")
    #expect(processor.process("I think so, um.") == "I think so.")
    #expect(processor.process("Is it, uh? Yes") == "Is it? Yes")
    #expect(processor.process("длина 5 мм и 35 mm lens") == "длина 5 мм и 35 mm lens")
    #expect(processor.process("а э б") == "а э б")
    #expect(processor.process("Um, uh, so... hmm, yes") == "So... yes")

    #expect(processor.process("First item. New line. Second item.") == "First item. \n. Second item.")
    #expect(processor.process("first new line, second") == "first \n, second")
    #expect(processor.process("first new line") == "first \n")
    #expect(processor.process("rm -rf x\ny\r\nz\u{1b}\u{3}\u{7f}\u{202e}\u{2028}\u{F728}\u{F702}end\n") == "rm -rf x y z end")
    // Used to loop forever: no capital exists, or the match ends inside a grapheme.
    #expect(processor.process("Um 𝐚bc") == "𝐚bc")
    #expect(!processor.process("Um a\u{301}b").isEmpty)
    // Used to backtrack exponentially in the number of dots.
    #expect(!processor.process("Mm" + String(repeating: ".", count: 60) + " ĸ").isEmpty)
    #expect(PostProcessor(removeFillers: true, replacements: [Replacement(from: "smiley", to: ":)")])
        .process("hello smiley") == "hello :)")

    let verbatim = PostProcessor(removeFillers: false, replacements: [])
    #expect(verbatim.process(" Um, hello ") == "Um, hello")
}

@Test func insertionChunksNeverSplitGraphemes() {
    let text = "Привет, world! 👨‍👩‍👧‍👦 flags 🇷🇺🇬🇧 and 😀😀😀😀😀😀😀😀😀😀😀😀 e\u{301} done"
    let chunks = TextInserter.chunks(text)

    #expect(chunks.joined() == text)
    #expect(chunks.count > 1)
    let graphemes = Set(text.map(String.init))
    for chunk in chunks {
        #expect(chunk.utf16.count <= 20)
        #expect(chunk.allSatisfy { graphemes.contains(String($0)) })
        #expect(String(decoding: Array(chunk.utf16), as: UTF16.self) == chunk)
    }
    #expect(TextInserter.chunks("") == [])
    #expect(TextInserter.chunks("one\n\ntwo") == ["one", "\n", "\n", "two"])
}

@Test func scanFindsModelsByContentNotName() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let layouts: [String: [String]] = [
        "whatever-name": ["Preprocessor.mlmodelc", "Encoder.mlmodelc", "Decoder.mlmodelc", "JointDecisionv3.mlmodelc", "parakeet_vocab.json"],
        "english": ["Preprocessor.mlmodelc", "Encoder.mlmodelc", "Decoder.mlmodelc", "JointDecision.mlmodelc", "parakeet_vocab.json"],
        "parakeet-tdt-0.6b-v3-coreml": ["Preprocessor.mlmodelc", "Decoder.mlmodelc", "JointDecisionv3.mlmodelc", "parakeet_vocab.json"],
        "no-vocab": ["Preprocessor.mlmodelc", "Encoder.mlmodelc", "Decoder.mlmodelc", "JointDecisionv3.mlmodelc"],
        "empty": [],
    ]
    for (folder, entries) in layouts {
        for entry in entries {
            let url = root.appendingPathComponent(folder).appendingPathComponent(entry)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if entry.hasSuffix(".json") {
                try Data("{}".utf8).write(to: url)
            } else {
                try fm.createDirectory(at: url, withIntermediateDirectories: true)
            }
        }
        try fm.createDirectory(at: root.appendingPathComponent(folder), withIntermediateDirectories: true)
    }
    try Data().write(to: root.appendingPathComponent("stray-file.txt"))

    let models = try Model.scan(root)

    #expect(models.map(\.name) == ["english", "whatever-name"])
    #expect(models.map(\.kind) == [.parakeetV2, .parakeetV3])
}

@MainActor @Test func hotkeySwallowsOnlyItsOwnKeyAndReportsPressAndReleaseInOrder() async throws {
    let preferences = Preferences()
    let hotkey = preferences.hotkey
    let monitor = HotkeyMonitor(preferences: preferences)
    var log: [String] = []
    monitor.onPress = { log.append("press") }
    monitor.onRelease = { log.append("release") }

    func send(_ type: CGEventType, key: Int64? = nil, flags: UInt64? = nil, tag: Int64 = 0) throws -> Bool {
        let event = try #require(
            CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(key ?? hotkey.keyCode), keyDown: type == .keyDown))
        event.flags = CGEventFlags(rawValue: flags ?? hotkey.modifiers)
        event.setIntegerValueField(.eventSourceUserData, value: tag)
        return monitor.handle(type, event)
    }

    #expect(try !send(.keyDown, key: hotkey.keyCode + 1))
    #expect(try !send(.keyDown, flags: hotkey.modifiers ^ CGEventFlags.maskShift.rawValue))
    #expect(try !send(.keyDown, tag: TextInserter.eventTag))
    #expect(try !send(.keyUp))
    #expect(try send(.keyDown))
    #expect(try send(.keyDown))
    #expect(try send(.keyUp, flags: 0))
    monitor.isPaused = true
    #expect(try !send(.keyDown))
    monitor.isPaused = false
    #expect(try send(.keyDown))
    #expect(try !send(.tapDisabledByTimeout))

    #expect(log.isEmpty)
    await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
    #expect(log == ["press", "release", "press", "release"])
}

@Test func updaterReadsTheVersionFromTheTagURLAndAllowsOnlyGitHubOverHTTPS() {
    func version(_ url: String) -> String? { Updater.version(fromTagURL: URL(string: url)) }
    #expect(version("https://github.com/MrJeleika/SuperMegaVoice/releases/tag/v1.42") == "1.42")
    #expect(version("https://github.com/MrJeleika/SuperMegaVoice/releases/latest") == nil)
    #expect(version("https://github.com/MrJeleika/SuperMegaVoice/releases") == nil)
    #expect(version("https://github.com/MrJeleika/SuperMegaVoice/releases/tag/1.42") == nil)
    #expect(version("https://github.com/MrJeleika/SuperMegaVoice/releases/tag/v") == nil)
    #expect(version("https://github.com/MrJeleika/SuperMegaVoice/releases/tag/v1.42-beta") == nil)
    #expect(version("https://github.com/MrJeleika/SuperMegaVoice/releases/tag/v1%2F..%2F2") == nil)
    #expect(Updater.version(fromTagURL: nil) == nil)

    #expect(Updater.isNewer("1.10", than: "1.9"))
    #expect(Updater.isNewer("1.42", than: "0.1.0"))
    #expect(!Updater.isNewer("1.42", than: "1.42"))
    #expect(!Updater.isNewer("1.9", than: "1.10"))

    func allowed(_ url: String) -> Bool { Updater.isAllowed(URL(string: url)) }
    #expect(allowed("https://github.com/MrJeleika/SuperMegaVoice/releases/download/v1.42/SuperMegaVoice.zip"))
    #expect(allowed("https://release-assets.githubusercontent.com/github-production-release-asset/1/2"))
    #expect(!allowed("http://github.com/MrJeleika/SuperMegaVoice/releases/latest"))
    #expect(!allowed("https://github.com.evil.example/x"))
    #expect(!allowed("https://evilgithubusercontent.com/x"))
    #expect(!allowed("https://example.com/github.com"))
    #expect(!Updater.isAllowed(nil))
}

@Test func updaterRejectsATamperedOrDifferentlySignedBundle() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    func makeApp(_ name: String, version: String) throws -> URL {
        let app = root.appendingPathComponent(name)
        try fm.createDirectory(at: app.appending(path: "Contents/MacOS"), withIntermediateDirectories: true)
        try fm.copyItem(atPath: "/usr/bin/true", toPath: app.appending(path: "Contents/MacOS/Fake").path)
        try PropertyListSerialization.data(
            fromPropertyList: [
                "CFBundleIdentifier": "local.test.fake", "CFBundleExecutable": "Fake", "CFBundlePackageType": "APPL",
                "CFBundleShortVersionString": version,
            ], format: .xml, options: 0
        ).write(to: app.appending(path: "Contents/Info.plist"))
        _ = try run("/usr/bin/codesign", ["--force", "--sign", "-", app.path])
        return app
    }
    let installed = try makeApp("Installed.app", version: "1.0")
    let requirement = try Updater.requirement(of: installed)

    let same = root.appendingPathComponent("Same.app")
    try fm.copyItem(at: installed, to: same)
    try Updater.verify(same, satisfies: requirement)

    try Data("extra".utf8).write(to: same.appending(path: "Contents/Resources.txt"))
    #expect(throws: (any Error).self) { try Updater.verify(same, satisfies: requirement) }
    #expect(throws: (any Error).self) {
        try Updater.verify(try makeApp("Other.app", version: "2.0"), satisfies: requirement)
    }
    #expect(throws: (any Error).self) { try Updater.requirement(of: root) }
}

private let realModelsFolder = URL.homeDirectory.appending(path: "Library/Application Support/FluidAudio/Models")

@Test(.enabled(if: FileManager.default.fileExists(atPath: realModelsFolder.path), "no local models folder"))
func transcribesSynthesizedSpeechWithRealModel() async throws {
    let model = try #require(try Model.scan(realModelsFolder).first { $0.kind == .parakeetV3 })
    let transcriber = try ParakeetTranscriber(folder: model.url, v3: true)

    let english = try await transcriber.transcribe(
        try speech("The quick brown fox jumps over the lazy dog.", voice: "Samantha"))
    for word in ["quick", "brown", "fox", "lazy", "dog"] {
        #expect(english.lowercased().contains(word))
    }

    let voices = try run("/usr/bin/say", ["-v", "?"])
    guard voices.contains("Milena") else { return }
    let russian = try await transcriber.transcribe(
        try speech("Сегодня хорошая погода, и мы идём гулять в парк.", voice: "Milena"))
    for word in ["сегодня", "хорошая", "погода", "парк"] {
        #expect(russian.lowercased().contains(word))
    }
}

private func speech(_ text: String, voice: String) throws -> [Float] {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
    defer { try? FileManager.default.removeItem(at: url) }
    _ = try run("/usr/bin/say", ["-v", voice, "-o", url.path, "--data-format=LEF32@16000", text])

    let file = try AVAudioFile(forReading: url)
    let buffer = try #require(
        AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
    try file.read(into: buffer)
    let samples = try #require(buffer.floatChannelData)[0]
    return Array(UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength)))
}

private func run(_ tool: String, _ arguments: [String]) throws -> String {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = arguments
    process.standardOutput = pipe
    try process.run()
    let output = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    #expect(process.terminationStatus == 0)
    return String(decoding: output, as: UTF8.self)
}
