import AppKit
import SwiftUI

struct ShortcutRecorder: View {
    @Environment(AppState.self) private var app
    @State private var monitor: Any?

    var body: some View {
        Button(monitor == nil ? app.preferences.hotkey.label : "Press a shortcut…") {
            if monitor == nil { begin() } else { end() }
        }
        .help("Click, then press a key together with ⌃, ⌥, ⇧ or ⌘. Esc cancels.")
        .onDisappear(perform: end)
        // Otherwise switching away mid-capture would leave the global shortcut paused.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in end() }
    }

    private func begin() {
        app.isCapturingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let modifiers = UInt64(event.modifierFlags.rawValue) & Hotkey.modifierMask
            if modifiers == 0 {
                if event.keyCode == 53 { end() } else { NSSound.beep() }
                return nil
            }
            app.preferences.hotkey = Hotkey(
                keyCode: Int64(event.keyCode), modifiers: modifiers,
                key: Hotkey.keyName(keyCode: event.keyCode, characters: event.characters(byApplyingModifiers: [])))
            end()
            return nil
        }
    }

    private func end() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        app.isCapturingShortcut = false
    }
}
