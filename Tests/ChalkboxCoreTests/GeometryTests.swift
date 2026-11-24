import CoreGraphics
import Testing
@testable import ChalkboxCore

/// Primary: 3440×1440 ultrawide with a 25pt menu bar and no Dock.
private let primaryFrame = CGRect(x: 0, y: 0, width: 3440, height: 1440)
private let primaryVisible = CGRect(x: 0, y: 0, width: 3440, height: 1415)
/// MacBook placed above the primary, horizontally offset.
private let aboveFrame = CGRect(x: 964, y: 1440, width: 1512, height: 982)
/// MacBook placed left of the primary, bottom-aligned.
private let leftFrame = CGRect(x: -1512, y: 0, width: 1512, height: 982)

@Suite struct UnitCocoaTests {
    @Test func leftHalfOnPrimary() {
        let r = Geometry.cocoaRect(for: UnitRect(x: 0, y: 0, w: 0.5, h: 1), in: primaryVisible)
        #expect(r == CGRect(x: 0, y: 0, width: 1720, height: 1415))
    }

    @Test func topRightQuarterUsesTopLeftOrigin() {
        let r = Geometry.cocoaRect(for: UnitRect(x: 0.5, y: 0, w: 0.5, h: 0.5), in: primaryVisible)
        #expect(r == CGRect(x: 1720, y: 707.5, width: 1720, height: 707.5))
    }

    @Test func roundTrip() {
        let unit = UnitRect(x: 0.25, y: 0.1, w: 0.5, h: 0.3)
        for frame in [primaryVisible, aboveFrame, leftFrame] {
            let back = Geometry.unitRect(for: Geometry.cocoaRect(for: unit, in: frame), in: frame)
            #expect(abs(back.x - unit.x) < 1e-9)
            #expect(abs(back.y - unit.y) < 1e-9)
            #expect(abs(back.w - unit.w) < 1e-9)
            #expect(abs(back.h - unit.h) < 1e-9)
        }
    }
}

@Suite struct CocoaAXTests {
    let primaryMaxY = primaryFrame.maxY

    @Test func primaryTopLeft() {
        // Window at the top-left of the primary visible area (just under the menu bar).
        let cocoa = CGRect(x: 0, y: 415, width: 800, height: 1000)
        let ax = Geometry.axRect(fromCocoa: cocoa, primaryMaxY: primaryMaxY)
        #expect(ax == CGRect(x: 0, y: 25, width: 800, height: 1000))
    }

    @Test func screenAbovePrimaryHasNegativeAXY() {
        let full = Geometry.cocoaRect(for: UnitRect(x: 0, y: 0, w: 1, h: 1), in: aboveFrame)
        let ax = Geometry.axRect(fromCocoa: full, primaryMaxY: primaryMaxY)
        #expect(ax == CGRect(x: 964, y: -982, width: 1512, height: 982))
    }

    @Test func screenLeftOfPrimaryHasNegativeAXX() {
        let full = Geometry.cocoaRect(for: UnitRect(x: 0, y: 0, w: 1, h: 1), in: leftFrame)
        let ax = Geometry.axRect(fromCocoa: full, primaryMaxY: primaryMaxY)
        #expect(ax == CGRect(x: -1512, y: 458, width: 1512, height: 982))
    }

    @Test func flipIsItsOwnInverse() {
        let r = CGRect(x: -300, y: 1700, width: 500, height: 400)
        let back = Geometry.cocoaRect(
            fromAX: Geometry.axRect(fromCocoa: r, primaryMaxY: primaryMaxY),
            primaryMaxY: primaryMaxY
        )
        #expect(back == r)
    }
}

@Suite struct ScreenSelectionTests {
    let frames = [primaryFrame, aboveFrame, leftFrame]

    @Test func picksLargestOverlap() {
        // Mostly on the left monitor, a sliver on the primary.
        let window = CGRect(x: -1000, y: 100, width: 1100, height: 500)
        #expect(Geometry.indexOfBestOverlap(for: window, in: frames) == 2)
    }

    @Test func windowOnScreenAbove() {
        let window = CGRect(x: 1200, y: 1600, width: 600, height: 400)
        #expect(Geometry.indexOfBestOverlap(for: window, in: frames) == 1)
    }

    @Test func offscreenWindowHasNoScreen() {
        let window = CGRect(x: 10_000, y: 10_000, width: 10, height: 10)
        #expect(Geometry.indexOfBestOverlap(for: window, in: frames) == nil)
    }
}

@Suite struct ViewSpaceTests {
    @Test func visibleRectInViewAccountsForMenuBar() {
        let v = Geometry.visibleRectInView(visibleFrame: primaryVisible, screenFrame: primaryFrame)
        #expect(v == CGRect(x: 0, y: 25, width: 3440, height: 1415))
    }

    @Test func visibleRectOnSecondaryWithDockOnLeft() {
        let visible = CGRect(x: -1440, y: 0, width: 1440, height: 957)
        let v = Geometry.visibleRectInView(visibleFrame: visible, screenFrame: leftFrame)
        #expect(v == CGRect(x: 72, y: 25, width: 1440, height: 957))
    }

    @Test func unitPointRoundTrip() {
        let v = CGRect(x: 0, y: 25, width: 3440, height: 1415)
        let unit = UnitRect(x: 0.25, y: 0.5, w: 0.5, h: 0.5)
        let view = Geometry.viewRect(for: unit, in: v)
        let p = Geometry.unitPoint(for: CGPoint(x: view.minX, y: view.minY), in: v)
        #expect(abs(p.x - 0.25) < 1e-9)
        #expect(abs(p.y - 0.5) < 1e-9)
    }
}

@Suite struct GapTests {
    @Test func insetsEverySide() {
        let r = Geometry.inset(CGRect(x: 0, y: 0, width: 100, height: 100), gap: 10)
        #expect(r == CGRect(x: 10, y: 10, width: 80, height: 80))
    }

    @Test func zeroGapIsIdentity() {
        let r = CGRect(x: 1, y: 2, width: 3, height: 4)
        #expect(Geometry.inset(r, gap: 0) == r)
    }

    @Test func hugeGapDoesNotCollapse() {
        let r = Geometry.inset(CGRect(x: 0, y: 0, width: 20, height: 20), gap: 50)
        #expect(r.width >= 2 && r.height >= 2)
    }
}
