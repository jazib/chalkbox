import AppKit
import ApplicationServices
import ChalkboxCore

/// Drag-to-snap: while a window is being dragged with Shift held, show the boxes on the screen
/// under the cursor and snap the window into the highlighted one on mouse-up.
///
/// Uses passive global event monitors (they observe, never consume), so the app's own drag
/// carries on normally and the snap is applied once it ends.
@MainActor
final class DragSnapController {
    private let model: AppModel
    private var monitors: [Any] = []
    private let overlay = SnapOverlay()

    /// State for the current mouse press.
    private struct Drag {
        var window: AXUIElement?
        var initialFrame: CGRect?
        var lookedUp = false
        var isWindowDrag = false
        var cancelled = false
        var target: UUID?
    }

    private var drag: Drag?
    private let systemWide: AXUIElement = {
        let element = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(element, 0.15)
        return element
    }()

    init(model: AppModel) {
        self.model = model
    }

    func start() {
        guard monitors.isEmpty else { return }
        let handlers: [(NSEvent.EventTypeMask, (NSEvent) -> Void)] = [
            (.leftMouseDown, { [weak self] _ in self?.mouseDown() }),
            (.leftMouseDragged, { [weak self] e in self?.mouseDragged(e) }),
            (.leftMouseUp, { [weak self] _ in self?.mouseUp() }),
            (.flagsChanged, { [weak self] e in self?.flagsChanged(e) }),
            (.keyDown, { [weak self] e in self?.keyDown(e) }),
        ]
        for (mask, handler) in handlers {
            if let monitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { event in
                MainActor.assumeIsolated { handler(event) }
            }) {
                monitors.append(monitor)
            }
        }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        endDrag()
    }

    // MARK: Events

    private func mouseDown() {
        drag = Drag()
    }

    private func mouseDragged(_ event: NSEvent) {
        guard model.config.dragSnapEnabled, model.isTrusted, var drag, !drag.cancelled else { return }
        defer { self.drag = drag }

        // Find the window under the cursor on the first drag event, then wait for it to move.
        if !drag.lookedUp {
            drag.lookedUp = true
            drag.window = windowUnderCursor()
            drag.initialFrame = drag.window?.axFrame
            return
        }
        guard let window = drag.window, let initial = drag.initialFrame else { return }
        if !drag.isWindowDrag {
            guard let now = window.axFrame else { return }
            // Moved but not resized: a title-bar drag, not a resize or a drag inside the window.
            let moved = abs(now.minX - initial.minX) > 1 || abs(now.minY - initial.minY) > 1
            let resized = abs(now.width - initial.width) > 1 || abs(now.height - initial.height) > 1
            guard moved, !resized else { return }
            drag.isWindowDrag = true
        }
        updateOverlay(&drag, shift: event.modifierFlags.contains(.shift))
    }

    private func flagsChanged(_ event: NSEvent) {
        guard var drag, drag.isWindowDrag, !drag.cancelled else { return }
        updateOverlay(&drag, shift: event.modifierFlags.contains(.shift))
        self.drag = drag
    }

    private func keyDown(_ event: NSEvent) {
        guard event.keyCode == 53, var drag, drag.isWindowDrag else { return } // Esc
        drag.cancelled = true
        drag.target = nil
        self.drag = drag
        overlay.hide()
    }

    private func mouseUp() {
        defer { endDrag() }
        guard let drag, drag.isWindowDrag, !drag.cancelled,
              let window = drag.window, let id = drag.target, let box = model.box(id)
        else { return }
        let origin = drag.initialFrame
        // Let the app finish its own drag before resizing.
        Task { @MainActor [model] in
            try? await Task.sleep(for: .milliseconds(60))
            model.apply(box, to: window, from: origin)
        }
    }

    private func endDrag() {
        drag = nil
        overlay.hide()
    }

    // MARK: Overlay

    private func updateOverlay(_ drag: inout Drag, shift: Bool) {
        guard shift, let screen = NSScreen.underMouse else {
            drag.target = nil
            overlay.hide()
            return
        }
        let info = ScreenInfo(screen)
        let boxes = model.boxes(on: screen)
        let mouse = NSEvent.mouseLocation
        let point = CGPoint(x: mouse.x - info.frame.minX, y: info.frame.maxY - mouse.y)
        let rects = boxes.map { (id: $0.id, rect: Geometry.viewRect(for: $0.rect, in: info.visibleRect)) }
        drag.target = SnapTargeting.target(at: point, rects: rects)
        overlay.show(on: screen, info: info, boxes: boxes, target: drag.target)
    }

    // MARK: AX

    private func windowUnderCursor() -> AXUIElement? {
        guard let primaryMaxY = NSScreen.primary?.frame.maxY else { return nil }
        let mouse = NSEvent.mouseLocation
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(
            systemWide, Float(mouse.x), Float(primaryMaxY - mouse.y), &element
        ) == .success, let element
        else { return nil }
        guard element.pid != ProcessInfo.processInfo.processIdentifier else { return nil }
        if element.attribute(kAXRoleAttribute) as String? == kAXWindowRole { return element }
        if let window: AXUIElement = element.attribute(kAXWindowAttribute) { return window }
        return element.pid.flatMap {
            AXUIElementCreateApplication($0).attribute(kAXFocusedWindowAttribute)
        }
    }
}

/// Click-through overlay that shows the boxes and highlights the drop target.
@MainActor
private final class SnapOverlay {
    private var panel: OverlayPanel?
    private var view: SnapOverlayView?

    func show(on screen: NSScreen, info: ScreenInfo, boxes: [Box], target: UUID?) {
        if panel?.screen != screen || view?.info != info {
            hide()
            let panel = OverlayPanel(screen: screen)
            panel.ignoresMouseEvents = true
            let view = SnapOverlayView(info: info)
            view.frame = CGRect(origin: .zero, size: screen.frame.size)
            panel.contentView = view
            panel.orderFrontRegardless()
            self.panel = panel
            self.view = view
        }
        guard let view else { return }
        if view.boxes != boxes || view.target != target {
            view.boxes = boxes
            view.target = target
            view.needsDisplay = true
        }
    }

    func hide() {
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
        view = nil
    }
}

private final class SnapOverlayView: NSView {
    let info: ScreenInfo
    var boxes: [Box] = []
    var target: UUID?

    init(info: ScreenInfo) {
        self.info = info
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.15).setFill()
        bounds.fill()
        let accent = OverlayStyle.accent
        // Larger first so smaller boxes stay visible; target last.
        let ordered = boxes.sorted { a, b in
            if a.id == target { return false }
            if b.id == target { return true }
            return a.rect.w * a.rect.h > b.rect.w * b.rect.h
        }
        for box in ordered {
            let isTarget = box.id == target
            let r = Geometry.viewRect(for: box.rect, in: info.visibleRect).insetBy(dx: 4, dy: 4)
            let path = NSBezierPath(roundedRect: r, xRadius: 10, yRadius: 10)
            accent.withAlphaComponent(isTarget ? 0.42 : 0.10).setFill()
            path.fill()
            path.lineWidth = isTarget ? 3 : 1.5
            (isTarget ? NSColor.white : accent.withAlphaComponent(0.7)).setStroke()
            path.stroke()
            let label = OverlayStyle.label(box.name, size: isTarget ? 20 : 15, alpha: isTarget ? 1 : 0.75)
            let size = label.size()
            label.draw(at: CGPoint(x: r.midX - size.width / 2, y: r.midY - size.height / 2))
        }
    }
}
