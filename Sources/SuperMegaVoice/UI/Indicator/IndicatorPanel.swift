import AppKit
import SwiftUI

final class IndicatorPanel: NSPanel {
    private var isWanted = false

    init(app: AppState) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 160, height: 72),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        contentView = NSHostingView(rootView: IndicatorView(app: app))
    }

    func setVisible(_ visible: Bool) {
        isWanted = visible
        if visible {
            guard !isVisible, let screen = NSScreen.main else { return }
            setFrameOrigin(NSPoint(x: screen.frame.midX - frame.width / 2, y: screen.visibleFrame.minY + 20))
            orderFrontRegardless()
        } else {
            // Leaves time for the capsule's exit animation.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                if !self.isWanted { self.orderOut(nil) }
            }
        }
    }
}
