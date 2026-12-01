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
    public mutating func recordSnap(_ window: Window, from current: CGRect, to snapped: CGRect) {
        if let entry = entries[window], isClose(entry.snapped, current) {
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

    private func isClose(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
            && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }
}
