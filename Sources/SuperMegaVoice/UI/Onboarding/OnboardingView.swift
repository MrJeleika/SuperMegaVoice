import SwiftUI

struct OnboardingView: View {
    let app: AppState

    var body: some View {
        let isReady = app.microphoneGranted && app.keyboardGranted
        let shortcut = app.preferences.hotkey.label
        let hint =
            if app.activeModel == nil {
                "Next: add a model in Settings › Models."
            } else if app.preferences.mode == .toggle {
                "Press \(shortcut) and speak, press again to insert."
            } else {
                "Hold \(shortcut) and speak."
            }

        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Two permissions").font(.title2.weight(.semibold))
                Text("Super Mega Voice works entirely on this Mac. It has no network access.")
                    .foregroundStyle(.secondary)
            }
            row(
                "Microphone", granted: app.microphoneGranted,
                reason: "To record your voice while you dictate. The microphone is off the rest of the time.",
                action: app.requestMicrophone)
            row(
                "Accessibility", granted: app.keyboardGranted,
                reason: "To notice the shortcut in any app and to type the transcribed text at your cursor. "
                    + "Enable Super Mega Voice in the list that opens. "
                    + "If it is not there, press + and add it from Applications.",
                action: app.requestKeyboard)
            HStack {
                if isReady {
                    Text(hint).foregroundStyle(.secondary)
                }
                Spacer()
                Button(isReady ? "Done" : "Later", action: app.closeOnboarding)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 440)
        .animation(.snappy(duration: 0.25), value: isReady)
    }

    private func row(_ title: String, granted: Bool, reason: String, action: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: granted ? "checkmark.circle.fill" : "circle.dashed")
                .font(.title3)
                .foregroundStyle(granted ? .green : .secondary)
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                Text(reason).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Grant…", action: action).opacity(granted ? 0 : 1).disabled(granted)
        }
    }
}
