import AppKit
import SwiftUI

/// A short message near the bottom of the screen under the mouse, for changes that have no
/// other visible effect (such as switching box sets with a shortcut).
@MainActor
enum Toast {
    private static var panel: NSPanel?
    private static var dismissal: Task<Void, Never>?

    static func show(_ text: String, symbol: String, for duration: Duration = .milliseconds(1100)) {
        dismissal?.cancel()
        panel?.orderOut(nil)

        let view = NSHostingView(rootView: ToastView(text: text, symbol: symbol))
        let size = view.fittingSize
        let panel = NSPanel(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentView = view
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        if let visible = (NSScreen.underMouse ?? NSScreen.main)?.visibleFrame {
            panel.setFrameOrigin(CGPoint(
                x: visible.midX - size.width / 2,
                y: visible.minY + visible.height * 0.18
            ))
        }
        panel.orderFrontRegardless()
        self.panel = panel

        dismissal = Task { @MainActor in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
            if Toast.panel === panel { Toast.panel = nil }
        }
    }
}

private struct ToastView: View {
    let text: String
    let symbol: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.title2.weight(.semibold))
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .environment(\.colorScheme, .dark)
            .fixedSize()
    }
}
