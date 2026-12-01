import CoreGraphics
import Foundation
import Testing
@testable import ChalkboxCore

private func approx(_ a: UnitRect, _ b: UnitRect) -> Bool {
    abs(a.x - b.x) < 1e-9 && abs(a.y - b.y) < 1e-9 && abs(a.w - b.w) < 1e-9 && abs(a.h - b.h) < 1e-9
}

@Suite struct GridTests {
    let grid = BoxGrid(columns: 12, rows: 12)

    @Test func snapsToNearestLine() {
        #expect(grid.snapX(0.04) == 0)
        #expect(grid.snapX(0.05) == 1.0 / 12)
        #expect(grid.snapX(1.2) == 1)
    }

    @Test func snappedKeepsAtLeastOneCell() {
        let r = grid.snapped(UnitRect(x: 0.5, y: 0.5, w: 0.01, h: 0.01))
        #expect(abs(r.w - 1.0 / 12) < 1e-9)
        #expect(abs(r.h - 1.0 / 12) < 1e-9)
    }

    @Test func snappedAtFarEdgeGrowsInward() {
        let r = grid.snapped(UnitRect(x: 0.999, y: 0.999, w: 0.001, h: 0.001))
        #expect(approx(r, UnitRect(x: 11.0 / 12, y: 11.0 / 12, w: 1.0 / 12, h: 1.0 / 12)))
    }

    @Test func cellCoverIsOrderIndependent() {
        let a = grid.cellCover(from: CGPoint(x: 0.10, y: 0.10), to: CGPoint(x: 0.30, y: 0.95))
        let b = grid.cellCover(from: CGPoint(x: 0.30, y: 0.95), to: CGPoint(x: 0.10, y: 0.10))
        #expect(a == b)
        #expect(approx(a, UnitRect(x: 1.0 / 12, y: 1.0 / 12, w: 3.0 / 12, h: 11.0 / 12)))
    }

    @Test func cellCoverSinglePointIsOneCell() {
        let r = grid.cellCover(from: CGPoint(x: 0.5, y: 0.5), to: CGPoint(x: 0.5, y: 0.5))
        #expect(approx(r, UnitRect(x: 6.0 / 12, y: 6.0 / 12, w: 1.0 / 12, h: 1.0 / 12)))
    }

    @Test func cellCoverClampsOutsidePoints() {
        let r = grid.cellCover(from: CGPoint(x: -0.2, y: -0.2), to: CGPoint(x: 1.4, y: 1.4))
        #expect(approx(r, UnitRect(x: 0, y: 0, w: 1, h: 1)))
    }

    @Test func moveSnapsAndClamps() {
        let third = UnitRect(x: 0, y: 0, w: 4.0 / 12, h: 1)
        let moved = grid.moved(third, dx: 0.26, dy: 0)
        #expect(approx(moved, UnitRect(x: 3.0 / 12, y: 0, w: 4.0 / 12, h: 1)))
        let pushed = grid.moved(third, dx: 5, dy: 5)
        #expect(approx(pushed, UnitRect(x: 8.0 / 12, y: 0, w: 4.0 / 12, h: 1)))
    }

    @Test func resizeRightEdge() {
        let r = UnitRect(x: 0, y: 0, w: 4.0 / 12, h: 1)
        let out = grid.resized(r, handle: .right, to: CGPoint(x: 0.49, y: 0.3))
        #expect(approx(out, UnitRect(x: 0, y: 0, w: 6.0 / 12, h: 1)))
    }

    @Test func resizeCannotCrossOppositeEdge() {
        let r = UnitRect(x: 4.0 / 12, y: 0, w: 4.0 / 12, h: 1)
        let out = grid.resized(r, handle: .left, to: CGPoint(x: 0.95, y: 0.5))
        #expect(approx(out, UnitRect(x: 7.0 / 12, y: 0, w: 1.0 / 12, h: 1)))
    }

    @Test func resizeCorner() {
        let r = UnitRect(x: 0.25, y: 0.25, w: 0.25, h: 0.25)
        let out = grid.resized(r, handle: .topLeft, to: CGPoint(x: 0.0, y: 0.1))
        #expect(approx(out, UnitRect(x: 0, y: 1.0 / 12, w: 0.5, h: 5.0 / 12)))
    }

    @Test func cellsCount() {
        let c = grid.cells(UnitRect(x: 0, y: 0, w: 1.0 / 3, h: 1))
        #expect(c.columns == 4 && c.rows == 12)
    }
}

@Suite struct HitTestingTests {
    let big = (id: UUID(), rect: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    let small = (id: UUID(), rect: CGRect(x: 100, y: 100, width: 200, height: 200))

    @Test func smallestBoxWinsBody() {
        let hit = HitTesting.hit(CGPoint(x: 200, y: 200), rects: [big, small], selected: nil)
        #expect(hit == .body(small.id))
    }

    @Test func innerEdgeBandResizes() {
        let hit = HitTesting.hit(CGPoint(x: 297, y: 200), rects: [big, small], selected: nil)
        #expect(hit == .handle(small.id, .right))
    }

    @Test func selectedHandleReachesOutside() {
        let hit = HitTesting.hit(CGPoint(x: 304, y: 304), rects: [big, small], selected: small.id)
        #expect(hit == .handle(small.id, .bottomRight))
    }

    @Test func emptySpace() {
        let hit = HitTesting.hit(CGPoint(x: 2000, y: 2000), rects: [big, small], selected: nil)
        #expect(hit == .empty)
    }
}

@Suite struct StoreTests {
    func tempStore() -> BoxStore {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("boxes-tests-\(UUID().uuidString)", isDirectory: true)
        return BoxStore(url: dir.appendingPathComponent("boxes.json"))
    }

    @Test func missingFileLoadsNil() throws {
        #expect(try tempStore().load() == nil)
    }

    @Test func saveThenLoadRoundTrips() throws {
        let store = tempStore()
        var config = BoxesConfig.seed(aspectRatio: 2.4)
        config.boxes[0].display = .specific("37D8832A-2D66-02CA-B9F7-8F30A301B230")
        config.boxes[1].shortcut = KeyCombo(keyCode: 18, modifiers: 6144)
        config.pickerShortcut = KeyCombo(keyCode: 49, modifiers: 6144)
        try store.save(config)
        #expect(try store.load() == config)
    }

    @Test func displayRefEncodesAsPlainString() throws {
        let box = Box(name: "x", rect: UnitRect(x: 0, y: 0, w: 1, h: 1), display: .specific("ABC"))
        let json = String(decoding: try BoxStore.encode(BoxesConfig(boxes: [box])), as: UTF8.self)
        #expect(json.contains("\"display\" : \"ABC\""))
    }

    @Test func handWrittenMinimalJSON() throws {
        let json = """
        { "boxes": [ { "name": "Left", "rect": { "x": 0, "y": 0, "w": 0.5, "h": 1 }, "display": "any" } ] }
        """
        let config = try BoxStore.decode(Data(json.utf8))
        #expect(config.gridColumns == 12)
        #expect(config.boxes.count == 1)
        #expect(config.boxes[0].display == .any)
    }

    @Test func futureVersionIsRejected() {
        #expect(throws: BoxStoreError.unsupportedVersion(99)) {
            try BoxStore.decode(Data(#"{"version": 99, "boxes": []}"#.utf8))
        }
    }

    @Test func garbageIsRejected() {
        #expect(throws: BoxStoreError.self) {
            try BoxStore.decode(Data("not json".utf8))
        }
    }
}

@Suite struct SnapTargetingTests {
    // Ultrawide-ish layout in points: thirds plus overlapping two-thirds.
    let leftThird = (id: UUID(), rect: CGRect(x: 0, y: 0, width: 1146, height: 1415))
    let centerThird = (id: UUID(), rect: CGRect(x: 1146, y: 0, width: 1147, height: 1415))
    let leftTwoThirds = (id: UUID(), rect: CGRect(x: 0, y: 0, width: 2293, height: 1415))

    var all: [(id: UUID, rect: CGRect)] { [leftThird, centerThird, leftTwoThirds] }

    @Test func nonOverlappingPicksContainingBox() {
        let only = [leftThird, centerThird]
        #expect(SnapTargeting.target(at: CGPoint(x: 100, y: 700), rects: only) == leftThird.id)
        #expect(SnapTargeting.target(at: CGPoint(x: 1200, y: 700), rects: only) == centerThird.id)
    }

    @Test func overlappingPicksNearestCentre() {
        #expect(SnapTargeting.target(at: CGPoint(x: 400, y: 700), rects: all) == leftThird.id)
        // Near the 1/3 line, the two-thirds box's centre is closest.
        #expect(SnapTargeting.target(at: CGPoint(x: 1100, y: 700), rects: all) == leftTwoThirds.id)
        #expect(SnapTargeting.target(at: CGPoint(x: 1800, y: 700), rects: all) == centerThird.id)
    }

    @Test func outsideEveryBoxIsNil() {
        #expect(SnapTargeting.target(at: CGPoint(x: 3000, y: 700), rects: all) == nil)
    }
}
