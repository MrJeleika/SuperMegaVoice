import SwiftUI

struct IndicatorView: View {
    let app: AppState

    // The logo's two-hump silhouette. AppState sizes its level history from this.
    static let ridge: [CGFloat] = [0.2, 0.4, 0.6, 0.65, 0.45, 0.3, 0.7, 1, 0.8, 0.35, 0.2]

    var body: some View {
        let isRecording = app.status == .recording
        let ink = Color(red: 0.173, green: 0.157, blue: 0.141)

        ZStack {
            if isRecording || app.status == .transcribing {
                TimelineView(.animation(paused: isRecording)) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate
                    HStack(spacing: 2) {
                        ForEach(Self.ridge.indices, id: \.self) { index in
                            let shape = Self.ridge[index]
                            // The newest level sits in the middle and older ones travel outwards.
                            let age = abs(index - Self.ridge.count / 2)
                            let level = isRecording ? CGFloat(app.levels[app.levels.count - 1 - age]) : 0.5
                            Rectangle()
                                .frame(width: shape < 0.4 ? 2 : shape < 0.7 ? 3 : 4, height: 3 + 21 * shape * level)
                                .frame(width: 4)
                                .opacity(isRecording ? 1 : 0.35 + 0.65 * max(0, sin(time * 6 - Double(index) * 0.6)))
                        }
                    }
                }
                .foregroundStyle(ink)
                .frame(height: 24)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color(red: 0.659, green: 0.580, blue: 0.455), in: Capsule())
                .overlay(Capsule().strokeBorder(ink.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
                .transition(.scale(scale: 0.7).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.smooth(duration: 0.12), value: app.levels)
        .animation(.bouncy(duration: 0.3), value: app.status)
        .accessibilityHidden(true)
    }
}
