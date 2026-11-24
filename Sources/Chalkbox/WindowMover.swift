import AppKit
import ApplicationServices
import ChalkboxCore

@MainActor
enum WindowMover {
    enum Failure: Error, CustomStringConvertible {
        case notTrusted
        case noWindow
        case noScreen
        case displayNotConnected

        var description: String {
            switch self {
            case .notTrusted: "Accessibility access is not granted"
            case .noWindow: "No focused window"
            case .noScreen: "Could not determine the window's screen"
            case .displayNotConnected: "The box's display is not connected"
            }
        }
    }

    /// Move `window` into `rect` (fractions of the target screen's visible frame).
    static func move(
        _ window: AXUIElement,
        to rect: UnitRect,
        display: DisplayRef,
        gap: Double
    ) -> Result<Void, Failure> {
        guard Accessibility.isTrusted else { return .failure(.notTrusted) }
        guard let current = window.axFrame else { return .failure(.noWindow) }
        guard let primaryMaxY = NSScreen.primary?.frame.maxY else { return .failure(.noScreen) }
        let windowScreen = NSScreen.bestScreen(forAX: current)
        guard let screen = display.targetScreen(windowScreen: windowScreen) else {
            return .failure(display.isConnected ? .noScreen : .displayNotConnected)
        }
        let cocoa = Geometry.inset(
            Geometry.cocoaRect(for: rect, in: screen.visibleFrame),
            gap: gap
        )
        let target = Geometry.axRect(fromCocoa: cocoa, primaryMaxY: primaryMaxY).integral

        if window.attribute("AXFullScreen") as Bool? == true {
            window.set("AXFullScreen", kCFBooleanFalse)
            // Leaving full screen animates; wait before resizing.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(800))
                setFrame(window, target)
            }
            return .success(())
        }
        setFrame(window, target)
        return .success(())
    }

    static func apply(_ box: Box, to window: AXUIElement, gap: Double) -> Result<Void, Failure> {
        move(window, to: box.rect, display: box.display, gap: gap)
    }

    /// Size → position → size, so moving between displays of different sizes isn't clamped.
    /// `AXEnhancedUserInterface` is switched off meanwhile, since apps that honour it animate
    /// or ignore resizes.
    private static func setFrame(_ window: AXUIElement, _ frame: CGRect) {
        let app = window.pid.map(AXUIElementCreateApplication)
        let enhanced = app?.attribute("AXEnhancedUserInterface") as Bool? == true
        if enhanced { app?.set("AXEnhancedUserInterface", kCFBooleanFalse) }
        defer { if enhanced { app?.set("AXEnhancedUserInterface", kCFBooleanTrue) } }

        if window.attribute(kAXMinimizedAttribute) as Bool? == true {
            window.set(kAXMinimizedAttribute, kCFBooleanFalse)
        }
        window.setSize(frame.size)
        window.setPosition(frame.origin)
        window.setSize(frame.size)
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
    }
}
