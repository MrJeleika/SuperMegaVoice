import SwiftUI

struct MicrophonePicker: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var preferences = app.preferences
        let devices = InputDevices.all()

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
}
