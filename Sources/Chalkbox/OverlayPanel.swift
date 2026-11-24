import AppKit
import ChalkboxCore

/// Borderless, non-activating, full-screen panel. It can take key status (for keyboard input)
/// without activating Chalkbox, so the target app stays frontmost.
final class OverlayPanel: NSPanel {
    /// Return true to swallow the key event.
    var keyHandler: ((NSEvent) -> Bool)?
    var onResignKey: (() -> Void)?

    init(screen: NSScreen) {
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        animationBehavior = .none
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let keyHandler, keyHandler(event) { return }
        super.sendEvent(event)
    }

    override func resignKey() {
        super.resignKey()
        onResignKey?()
    }
}

/// Snapshot of the screen an overlay covers.
struct ScreenInfo: Equatable {
    let uuid: String?
    let name: String
    let frame: CGRect
    let visibleFrame: CGRect

    init(_ screen: NSScreen) {
        uuid = screen.displayUUID
        name = screen.localizedName
        frame = screen.frame
        visibleFrame = screen.visibleFrame
    }

    /// Visible frame in the overlay's flipped view coordinates.
    var visibleRect: CGRect {
        Geometry.visibleRectInView(visibleFrame: visibleFrame, screenFrame: frame)
    }

    func shows(_ box: Box) -> Bool {
        switch box.display {
        case .any: true
        case .specific(let id): id == uuid
        }
    }
}

enum OverlayStyle {
    static let dim = NSColor.black.withAlphaComponent(0.45)
    static let dimOutsideVisible = NSColor.black.withAlphaComponent(0.6)
    static var accent: NSColor { .controlAccentColor }

    static func label(_ text: String, size: CGFloat, weight: NSFont.Weight = .semibold, alpha: CGFloat = 1)
        -> NSAttributedString
    {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.6)
        shadow.shadowBlurRadius = 3
        shadow.shadowOffset = .zero
        return NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor.white.withAlphaComponent(alpha),
            .shadow: shadow,
        ])
    }
}
