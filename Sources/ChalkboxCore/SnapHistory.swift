import CoreGraphics

/// Remembers the frame each window had before it was first moved into a box, so the window can be
/// put back. Kept in memory only; it is empty after a relaunch.
public struct SnapHistory<Window: Hashable> {
    private struct Entry {
        var original: CGRect
        var snapped: CGRect
    }

    private var entries: [Window: Entry] = [:]
    /// Oldest first, for eviction.
    private var order: [Window] = []
    private let limit: Int
    private let tolerance: CGFloat

    /// - Parameters:
    ///   - limit: how many windows to remember; the oldest is dropped beyond that.
    ///   - tolerance: how far (in points) a window may drift from where it was snapped and still
    ///     count as "still in its box".
    public init(limit: Int = 256, tolerance: CGFloat = 2) {
        self.limit = max(1, limit)
        self.tolerance = tolerance
    }

    public var count: Int { entries.count }

    /// Call after `window` was moved from `current` to `snapped`.
    ///
    /// If the window was still sitting where the last snap left it, the earlier original frame is
    /// kept, so going box → box → restore returns to the frame from before the first box.
    ///
    /// `positionSlack` widens how far the window may have moved (not resized) from its snapped
    /// position and still count as snapped. Drag-to-snap needs it: the starting frame is read
    /// a few points into the drag.
    public mutating func recordSnap(
        _ window: Window,
        from current: CGRect,
        to snapped: CGRect,
        positionSlack: CGFloat = 0
    ) {
        if let entry = entries[window], isClose(entry.snapped, current, positionSlack: positionSlack) {
            entries[window]?.snapped = snapped
            return
        }
        if entries[window] == nil {
            order.append(window)
            if order.count > limit {
                entries[order.removeFirst()] = nil
            }
        }
        entries[window] = Entry(original: current, snapped: snapped)
    }

    /// Call when a remembered window was moved to `snapped` from a frame that should not become
    /// its original (for example out of full screen). Does nothing for an unknown window.
    public mutating func updateSnapped(_ window: Window, to snapped: CGRect) {
        entries[window]?.snapped = snapped
    }

    /// The frame `window` would be restored to, if any.
    public func original(for window: Window) -> CGRect? {
        entries[window]?.original
    }

    /// Returns the frame to restore `window` to and forgets it.
    public mutating func takeOriginal(for window: Window) -> CGRect? {
        guard let entry = entries.removeValue(forKey: window) else { return nil }
        order.removeAll { $0 == window }
        return entry.original
    }

    private func isClose(_ a: CGRect, _ b: CGRect, positionSlack: CGFloat = 0) -> Bool {
        let slack = max(tolerance, positionSlack)
        return abs(a.minX - b.minX) <= slack && abs(a.minY - b.minY) <= slack
            && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }
}
