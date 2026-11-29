import SwiftUI

struct MenuBarIcon: View {
    let app: AppState

    var body: some View {
        let (symbol, state) =
            switch app.status {
            case .idle: app.activeModel == nil ? ("mic.slash", "no model") : ("waveform", "ready")
            case .recording: ("record.circle", "recording")
            case .transcribing: ("ellipsis", "transcribing")
            case .error: ("exclamationmark.triangle", "error")
            }
        Image(systemName: symbol).accessibilityLabel("Super Mega Voice, \(state)")
    }
}
