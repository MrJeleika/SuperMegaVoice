import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralTab().tabItem { Label("General", systemImage: "gearshape") }
            ModelsTab().tabItem { Label("Models", systemImage: "cpu") }
            TextTab().tabItem { Label("Text", systemImage: "character.cursor.ibeam") }
        }
        .frame(width: 500, height: 400)
    }
}
