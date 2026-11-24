import CoreGraphics
import Foundation

/// A columns × rows grid over a unit square. All editing operations snap to it.
public struct BoxGrid: Equatable, Sendable {
    public var columns: Int
    public var rows: Int

    public init(columns: Int, rows: Int) {
        self.columns = max(1, columns)
        self.rows = max(1, rows)
    }

    public var cellWidth: Double { 1 / Double(columns) }
    public var cellHeight: Double { 1 / Double(rows) }

    public func snapX(_ x: Double) -> Double { snap(x, columns) }
    public func snapY(_ y: Double) -> Double { snap(y, rows) }

    private func snap(_ value: Double, _ divisions: Int) -> Double {
        let n = Double(divisions)
        return min(max((value * n).rounded() / n, 0), 1)
    }

    /// Snap every edge to the nearest grid line, keeping at least one cell in each direction.
    public func snapped(_ r: UnitRect) -> UnitRect {
        var minX = snapX(r.x)
        var maxX = snapX(r.maxX)
        var minY = snapY(r.y)
        var maxY = snapY(r.maxY)
        if maxX - minX < cellWidth / 2 {
            if minX + cellWidth <= 1 + 1e-9 { maxX = minX + cellWidth } else { minX = maxX - cellWidth }
        }
        if maxY - minY < cellHeight / 2 {
            if minY + cellHeight <= 1 + 1e-9 { maxY = minY + cellHeight } else { minY = maxY - cellHeight }
        }
        return UnitRect(x: minX, y: minY, w: maxX - minX, h: maxY - minY)
    }

    /// The smallest set of whole cells covering both points (used while drawing a new box).
    public func cellCover(from a: CGPoint, to b: CGPoint) -> UnitRect {
        func cover(_ p: Double, _ q: Double, _ n: Int) -> (Double, Double) {
            let nd = Double(n)
            let lo = min(max(min(p, q), 0), 1)
            let hi = min(max(max(p, q), 0), 1)
            var start = (lo * nd).rounded(.down)
            var end = (hi * nd).rounded(.up)
            if end <= start { end = start + 1 }
            if end > nd { end = nd; start = min(start, nd - 1) }
            return (start / nd, end / nd)
        }
        let (x0, x1) = cover(Double(a.x), Double(b.x), columns)
        let (y0, y1) = cover(Double(a.y), Double(b.y), rows)
        return UnitRect(x: x0, y: y0, w: x1 - x0, h: y1 - y0)
    }

    /// `original` translated by (dx, dy), snapped to the grid and kept fully on screen.
    public func moved(_ original: UnitRect, dx: Double, dy: Double) -> UnitRect {
        let size = snapped(original)
        let w = size.w
        let h = size.h
        let x = min(max(snapX(original.x + dx), 0), 1 - w)
        let y = min(max(snapY(original.y + dy), 0), 1 - h)
        return UnitRect(x: snapX(x), y: snapY(y), w: w, h: h)
    }

    /// `original` with the edges named by `handle` dragged to `point`.
    /// Edges snap to grid lines, stay inside 0...1 and never cross the opposite edge.
    public func resized(_ original: UnitRect, handle: Handle, to point: CGPoint) -> UnitRect {
        let base = snapped(original)
        var minX = base.x
        var maxX = base.maxX
        var minY = base.y
        var maxY = base.maxY
        let px = snapX(Double(point.x))
        let py = snapY(Double(point.y))
        if handle.movesLeft { minX = min(px, maxX - cellWidth) }
        if handle.movesRight { maxX = max(px, minX + cellWidth) }
        if handle.movesTop { minY = min(py, maxY - cellHeight) }
        if handle.movesBottom { maxY = max(py, minY + cellHeight) }
        minX = max(0, minX)
        minY = max(0, minY)
        maxX = min(1, maxX)
        maxY = min(1, maxY)
        return UnitRect(x: minX, y: minY, w: maxX - minX, h: maxY - minY)
    }

    /// Size of a rect in whole cells (rounded), e.g. 4×12.
    public func cells(_ r: UnitRect) -> (columns: Int, rows: Int) {
        (Int((r.w * Double(columns)).rounded()), Int((r.h * Double(rows)).rounded()))
    }
}

public enum Handle: CaseIterable, Sendable {
    case top, bottom, left, right, topLeft, topRight, bottomLeft, bottomRight

    public var movesLeft: Bool { self == .left || self == .topLeft || self == .bottomLeft }
    public var movesRight: Bool { self == .right || self == .topRight || self == .bottomRight }
    public var movesTop: Bool { self == .top || self == .topLeft || self == .topRight }
    public var movesBottom: Bool { self == .bottom || self == .bottomLeft || self == .bottomRight }
}

public enum EditorHit: Equatable, Sendable {
    case handle(UUID, Handle)
    case body(UUID)
    case empty
}

public enum HitTesting {
    /// Decide what a mouse-down at `point` grabs. All rects are in the same (flipped) view space.
    ///
    /// Priority: the selected box's edges (also just outside it), then the inner edge band of any box
    /// (smallest first), then the smallest box containing the point.
    public static func hit(
        _ point: CGPoint,
        rects: [(id: UUID, rect: CGRect)],
        selected: UUID?,
        tolerance: CGFloat = 6
    ) -> EditorHit {
        if let selected, let entry = rects.first(where: { $0.id == selected }),
           let handle = handle(at: point, in: entry.rect, tolerance: tolerance, outside: true)
        {
            return .handle(selected, handle)
        }
        let bySize = rects.sorted { $0.rect.width * $0.rect.height < $1.rect.width * $1.rect.height }
        for entry in bySize where entry.rect.contains(point) {
            if let handle = handle(at: point, in: entry.rect, tolerance: tolerance, outside: false) {
                return .handle(entry.id, handle)
            }
        }
        if let entry = bySize.first(where: { $0.rect.contains(point) }) {
            return .body(entry.id)
        }
        return .empty
    }

    public static func handle(
        at p: CGPoint,
        in r: CGRect,
        tolerance t: CGFloat,
        outside: Bool
    ) -> Handle? {
        let outer = outside ? t : 0
        guard p.x >= r.minX - outer, p.x <= r.maxX + outer,
              p.y >= r.minY - outer, p.y <= r.maxY + outer
        else { return nil }
        // Keep the band thin relative to tiny boxes so their body stays grabbable.
        let tx = min(t, r.width / 4)
        let ty = min(t, r.height / 4)
        let left = p.x <= r.minX + tx
        let right = p.x >= r.maxX - tx
        let top = p.y <= r.minY + ty
        let bottom = p.y >= r.maxY - ty
        switch (left, right, top, bottom) {
        case (true, _, true, _): return .topLeft
        case (_, true, true, _): return .topRight
        case (true, _, _, true): return .bottomLeft
        case (_, true, _, true): return .bottomRight
        case (true, _, _, _): return .left
        case (_, true, _, _): return .right
        case (_, _, true, _): return .top
        case (_, _, _, true): return .bottom
        default: return nil
        }
    }
}

public enum SnapTargeting {
    /// The drop target for drag-to-snap: of the rects containing `point`, the one whose centre is
    /// nearest to it. Rects and point share one coordinate space (points, not fractions, so the
    /// distance isn't skewed by the screen's aspect ratio).
    public static func target(at point: CGPoint, rects: [(id: UUID, rect: CGRect)]) -> UUID? {
        rects
            .filter { $0.rect.contains(point) }
            .min { distance(point, $0.rect) < distance(point, $1.rect) }?
            .id
    }

    private static func distance(_ p: CGPoint, _ r: CGRect) -> CGFloat {
        hypot(p.x - r.midX, p.y - r.midY)
    }
}
