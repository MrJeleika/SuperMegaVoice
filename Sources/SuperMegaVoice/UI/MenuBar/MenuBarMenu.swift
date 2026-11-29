import SwiftUI

struct MenuBarMenu: View {
    @Environment(AppState.self) private var app
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        if case .error(let message) = app.status {
            Text(message)
            Divider()
        }
        Text(
            app.activeModel.map { "Model: \($0.name)" }
                ?? app.preferences.selectedModel.map { "Loading \($0)…" } ?? "No model")
        Text("Shortcut: \(app.preferences.hotkey.label)")
        MicrophonePicker()
        if !app.microphoneGranted || !app.keyboardGranted {
            Button("Finish Setup…") { app.showOnboarding() }
        }
        Divider()
        Button(app.isUpdating ? "Checking for Updates…" : "Check for Updates…") { app.checkForUpdates() }
            .disabled(app.isUpdating || app.status == .recording || app.status == .transcribing)
        Button("Settings…") {
            NSApp.activate(ignoringOtherApps: true)
            openSettings()
        }
        .keyboardShortcut(",")
        Button("Quit Super Mega Voice") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
