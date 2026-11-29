import SwiftUI

@main
struct SuperMegaVoiceApp: App {
    @State private var app = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuBarMenu().environment(app)
        } label: {
            MenuBarIcon(app: app)
        }
        Settings {
            SettingsView().environment(app)
        }
    }
}
