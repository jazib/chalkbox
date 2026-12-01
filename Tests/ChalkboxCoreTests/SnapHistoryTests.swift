import CoreGraphics
import Testing
@testable import ChalkboxCore

private let free = CGRect(x: 100, y: 120, width: 900, height: 700)
private let leftHalf = CGRect(x: 0, y: 25, width: 1720, height: 1415)
private let rightHalf = CGRect(x: 1720, y: 25, width: 1720, height: 1415)

@Suite struct SnapHistoryTests {
    @Test func restoresFrameFromBeforeTheSnap() {
        var history = SnapHistory<String>()
        history.recordSnap("w", from: free, to: leftHalf)
        #expect(history.original(for: "w") == free)
        #expect(history.takeOriginal(for: "w") == free)
    }

    @Test func restoringForgetsTheWindow() {
        var history = SnapHistory<String>()
        history.recordSnap("w", from: free, to: leftHalf)
        _ = history.takeOriginal(for: "w")
        #expect(history.takeOriginal(for: "w") == nil)
        #expect(history.count == 0)
    }

    @Test func boxToBoxKeepsTheFirstOriginal() {
        var history = SnapHistory<String>()
        history.recordSnap("w", from: free, to: leftHalf)
        history.recordSnap("w", from: leftHalf, to: rightHalf)
        #expect(history.original(for: "w") == free)
    }

    @Test func driftWithinToleranceStillCountsAsSnapped() {
        var history = SnapHistory<String>()
        history.recordSnap("w", from: free, to: leftHalf)
        history.recordSnap("w", from: leftHalf.offsetBy(dx: 1, dy: -1), to: rightHalf)
        #expect(history.original(for: "w") == free)
    }

    @Test func movingByHandThenSnappingRecordsTheNewFrame() {
        var history = SnapHistory<String>()
        let moved = CGRect(x: 300, y: 300, width: 800, height: 600)
        history.recordSnap("w", from: free, to: leftHalf)
        history.recordSnap("w", from: moved, to: rightHalf)
        #expect(history.original(for: "w") == moved)
    }

    @Test func positionSlackCoversADragThatAlreadyStarted() {
        var history = SnapHistory<String>()
        history.recordSnap("w", from: free, to: leftHalf)
        let dragged = leftHalf.offsetBy(dx: 30, dy: 12)
        history.recordSnap("w", from: dragged, to: rightHalf, positionSlack: 48)
        #expect(history.original(for: "w") == free)
    }

    @Test func positionSlackDoesNotExcuseAResize() {
        var history = SnapHistory<String>()
        history.recordSnap("w", from: free, to: leftHalf)
        let resized = leftHalf.insetBy(dx: 20, dy: 0)
        history.recordSnap("w", from: resized, to: rightHalf, positionSlack: 48)
        #expect(history.original(for: "w") == resized)
    }

    @Test func leavingFullScreenKeepsTheEarlierOriginal() {
        var history = SnapHistory<String>()
        history.recordSnap("w", from: free, to: leftHalf)
        history.updateSnapped("w", to: rightHalf)
        history.recordSnap("w", from: rightHalf, to: leftHalf)
        #expect(history.original(for: "w") == free)

        history.updateSnapped("unknown", to: rightHalf)
        #expect(history.original(for: "unknown") == nil)
    }

    @Test func windowsAreTrackedSeparately() {
        var history = SnapHistory<String>()
        history.recordSnap("a", from: free, to: leftHalf)
        history.recordSnap("b", from: rightHalf, to: leftHalf)
        #expect(history.original(for: "a") == free)
        #expect(history.original(for: "b") == rightHalf)
        #expect(history.original(for: "c") == nil)
    }

    @Test func oldestWindowIsDroppedBeyondTheLimit() {
        var history = SnapHistory<Int>(limit: 2)
        for window in 1...3 { history.recordSnap(window, from: free, to: leftHalf) }
        #expect(history.count == 2)
        #expect(history.original(for: 1) == nil)
        #expect(history.original(for: 3) == free)
    }
}
