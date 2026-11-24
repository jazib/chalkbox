import CoreGraphics
import Foundation

/// Coordinate conversions between unit rects, Cocoa screen space and AX screen space.
///
/// - Cocoa (`NSScreen.frame`, `visibleFrame`): origin bottom-left of the primary screen, y up.
/// - AX (`kAXPositionAttribute`): origin top-left of the primary screen, y down.
/// - Unit rects: fractions of a screen's visible frame, origin top-left.
/// - "View" space: a flipped view covering one screen's `frame`, origin top-left of that screen.
public enum Geometry {
    // MARK: Unit <-> Cocoa

    public static func cocoaRect(for unit: UnitRect, in visibleFrame: CGRect) -> CGRect {
        let width = unit.w * visibleFrame.width
        let height = unit.h * visibleFrame.height
        let x = visibleFrame.minX + unit.x * visibleFrame.width
        let y = visibleFrame.maxY - (unit.y + unit.h) * visibleFrame.height
        return CGRect(x: x, y: y, width: width, height: height)
    }

    public static func unitRect(for cocoa: CGRect, in visibleFrame: CGRect) -> UnitRect {
        UnitRect(
            x: (cocoa.minX - visibleFrame.minX) / visibleFrame.width,
            y: (visibleFrame.maxY - cocoa.maxY) / visibleFrame.height,
            w: cocoa.width / visibleFrame.width,
            h: cocoa.height / visibleFrame.height
        )
    }

    // MARK: Cocoa <-> AX

    /// `primaryMaxY` is `NSScreen.screens[0].frame.maxY` (the primary screen's height).
    public static func axRect(fromCocoa rect: CGRect, primaryMaxY: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryMaxY - rect.maxY, width: rect.width, height: rect.height)
    }

    /// The flip is its own inverse.
    public static func cocoaRect(fromAX rect: CGRect, primaryMaxY: CGFloat) -> CGRect {
        axRect(fromCocoa: rect, primaryMaxY: primaryMaxY)
    }

    // MARK: Gaps

    public static func inset(_ rect: CGRect, gap: Double) -> CGRect {
        guard gap > 0 else { return rect }
        let g = CGFloat(gap)
        let insetRect = rect.insetBy(dx: min(g, rect.width / 2 - 1), dy: min(g, rect.height / 2 - 1))
        return insetRect.isNull ? rect : insetRect
    }

    // MARK: Screen selection

    /// Index of the frame that overlaps `rect` the most, or nil if none overlap.
    /// All rects must be in the same coordinate space.
    public static func indexOfBestOverlap(for rect: CGRect, in frames: [CGRect]) -> Int? {
        var best: (index: Int, area: CGFloat)?
        for (index, frame) in frames.enumerated() {
            let overlap = frame.intersection(rect)
            guard !overlap.isNull else { continue }
            let area = overlap.width * overlap.height
            if area > 0, area > (best?.area ?? 0) {
                best = (index, area)
            }
        }
        return best?.index
    }

    // MARK: View space (flipped, one screen)

    /// The visible frame expressed in a flipped view that covers `screenFrame`.
    public static func visibleRectInView(visibleFrame: CGRect, screenFrame: CGRect) -> CGRect {
        CGRect(
            x: visibleFrame.minX - screenFrame.minX,
            y: screenFrame.maxY - visibleFrame.maxY,
            width: visibleFrame.width,
            height: visibleFrame.height
        )
    }

    public static func viewRect(for unit: UnitRect, in visibleRect: CGRect) -> CGRect {
        CGRect(
            x: visibleRect.minX + unit.x * visibleRect.width,
            y: visibleRect.minY + unit.y * visibleRect.height,
            width: unit.w * visibleRect.width,
            height: unit.h * visibleRect.height
        )
    }

    /// Fractional position of a view point inside the visible rect (may fall outside 0...1).
    public static func unitPoint(for viewPoint: CGPoint, in visibleRect: CGRect) -> CGPoint {
        CGPoint(
            x: (viewPoint.x - visibleRect.minX) / visibleRect.width,
            y: (viewPoint.y - visibleRect.minY) / visibleRect.height
        )
    }
}
