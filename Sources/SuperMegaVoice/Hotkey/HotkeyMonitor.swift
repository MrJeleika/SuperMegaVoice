import CoreGraphics
import Dispatch

final class HotkeyMonitor {
    var isPaused = false
    var onPress: () -> Void = {}
    var onRelease: () -> Void = {}

    private let preferences: Preferences
    private var tap: CFMachPort?
    private var isDown = false

    init(preferences: Preferences) {
        self.preferences = preferences
    }

    // Returns false until the user has allowed the app to control the computer (Accessibility pane).
    func start() -> Bool {
        if tap != nil { return true }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue)
        let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, info in
                guard let info else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(info).takeUnretainedValue()
                // The run loop source is added to the main run loop, so this always runs on the main thread.
                let swallow = MainActor.assumeIsolated { monitor.handle(type, event) }
                return swallow ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { return false }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        self.tap = tap
        return true
    }

    // Only decides whether to swallow the event. onPress and onRelease are dispatched, in order, so starting
    // or stopping the audio engine never runs inside the tap: a slow callback gets the tap disabled.
    func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            // The key-up may have been missed while the tap was off.
            if isDown {
                isDown = false
                DispatchQueue.main.async { self.onRelease() }
            }
            return false
        }
        let hotkey = preferences.hotkey
        guard !isPaused, event.getIntegerValueField(.eventSourceUserData) != TextInserter.eventTag,
            event.getIntegerValueField(.keyboardEventKeycode) == hotkey.keyCode
        else { return false }
        if type == .keyUp {
            guard isDown else { return false }
            isDown = false
            DispatchQueue.main.async { self.onRelease() }
            return true
        }
        if isDown { return true }
        guard event.flags.rawValue & Hotkey.modifierMask == hotkey.modifiers else { return false }
        isDown = true
        DispatchQueue.main.async { self.onPress() }
        return true
    }
}
