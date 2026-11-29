import ServiceManagement
import SwiftUI

struct GeneralTab: View {
    @Environment(AppState.self) private var app
    @State private var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        @Bindable var preferences = app.preferences
        let launchAtLogin = Binding(get: { launchesAtLogin }, set: { setLaunchAtLogin($0) })

        Form {
            Section {
                LabeledContent("Shortcut") { ShortcutRecorder() }
                Picker("Activation", selection: $preferences.mode) {
                    Text("Press to toggle").tag(Preferences.Mode.toggle)
                    Text("Hold to talk").tag(Preferences.Mode.pushToTalk)
                }
            }
            Section {
                MicrophonePicker()
            }
            Section {
                Toggle("Launch at login", isOn: launchAtLogin)
                if let loginError {
                    Text(loginError).font(.callout).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }
}
