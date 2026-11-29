import ServiceManagement
import SwiftUI

struct GeneralTab: View {
    @Environment(AppState.self) private var app
    @State private var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        @Bindable var preferences = app.preferences
        let launchAtLogin = Binding(get: { launchesAtLogin }, set: { setLaunchAtLogin($0) })
        let devices = InputDevices.all()

        Form {
            Section {
                LabeledContent("Shortcut") { ShortcutRecorder() }
                Picker("Activation", selection: $preferences.mode) {
                    Text("Press to toggle").tag(Preferences.Mode.toggle)
                    Text("Hold to talk").tag(Preferences.Mode.pushToTalk)
                }
            }
            Section {
                Picker("Microphone", selection: $preferences.inputDeviceUID) {
                    Text("System default").tag(String?.none)
                    ForEach(devices, id: \.uniqueID) { device in
                        Text(device.localizedName).tag(String?.some(device.uniqueID))
                    }
                    if let saved = preferences.inputDeviceUID, !devices.contains(where: { $0.uniqueID == saved }) {
                        Text("Saved microphone (disconnected)").tag(String?.some(saved))
                    }
                }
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
