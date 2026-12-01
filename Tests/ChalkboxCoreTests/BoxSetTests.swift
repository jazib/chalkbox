import Foundation
import Testing
@testable import ChalkboxCore

private func box(_ name: String, set: UUID? = nil) -> Box {
    Box(name: name, rect: UnitRect(x: 0, y: 0, w: 0.5, h: 1), set: set)
}

@Suite struct BoxSetTests {
    @Test func withoutSetsEveryBoxIsActive() {
        let config = BoxesConfig(boxes: [box("A"), box("B", set: UUID())])
        #expect(config.activeSetID == nil)
        #expect(config.activeBoxes.map(\.name) == ["A", "B"])
    }

    @Test func firstSetMovesExistingBoxesIntoDefault() {
        var config = BoxesConfig(boxes: [box("A"), box("B")])
        let meeting = config.addSet(named: "Meeting")
        #expect(config.sets.map(\.name) == ["Default", "Meeting"])
        #expect(config.activeSetID == meeting.id)
        #expect(config.activeBoxes.isEmpty)
        #expect(config.boxes.allSatisfy { $0.set == config.sets[0].id })
    }

    @Test func firstSetOnAnEmptyLayoutCreatesNoDefault() {
        var config = BoxesConfig()
        config.addSet(named: "Coding")
        #expect(config.sets.map(\.name) == ["Coding"])
    }

    @Test func laterSetsDoNotTouchExistingBoxes() {
        var config = BoxesConfig(boxes: [box("A")])
        config.addSet(named: "One")
        config.boxes.append(box("Shared"))
        config.addSet(named: "Two")
        #expect(config.sets.count == 3)
        #expect(config.boxes.first { $0.name == "Shared" }?.set == nil)
    }

    @Test func onlyTheActiveSetAndSharedBoxesAreActive() {
        let coding = BoxSet(name: "Coding")
        let meeting = BoxSet(name: "Meeting")
        var config = BoxesConfig(
            sets: [coding, meeting],
            activeSet: meeting.id,
            boxes: [box("C", set: coding.id), box("M", set: meeting.id), box("Shared")]
        )
        #expect(config.activeBoxes.map(\.name) == ["M", "Shared"])
        config.activeSet = coding.id
        #expect(config.activeBoxes.map(\.name) == ["C", "Shared"])
    }

    @Test func missingActiveSetFallsBackToTheFirst() {
        let coding = BoxSet(name: "Coding")
        let config = BoxesConfig(sets: [coding], activeSet: UUID(), boxes: [box("C", set: coding.id)])
        #expect(config.activeSetID == coding.id)
        #expect(config.activeSetName == "Coding")
        #expect(config.activeBoxes.count == 1)
    }

    @Test func boxInADeletedSetStaysReachable() {
        let coding = BoxSet(name: "Coding")
        let config = BoxesConfig(sets: [coding], boxes: [box("Orphan", set: UUID())])
        #expect(config.activeBoxes.map(\.name) == ["Orphan"])
    }

    @Test func removingASetKeepsItsBoxesInEverySet() {
        var config = BoxesConfig(boxes: [box("A")])
        let meeting = config.addSet(named: "Meeting")
        config.boxes.append(box("M", set: meeting.id))
        config.removeSet(meeting.id)
        #expect(config.sets.map(\.name) == ["Default"])
        #expect(config.activeSetID == config.sets[0].id)
        #expect(config.activeBoxes.map(\.name) == ["A", "M"])
        #expect(config.boxes.first { $0.name == "M" }?.set == nil)
    }

    @Test func removingTheLastSetMakesEverythingActive() {
        var config = BoxesConfig()
        let only = config.addSet(named: "Only")
        config.boxes.append(box("A", set: only.id))
        config.removeSet(only.id)
        #expect(config.sets.isEmpty)
        #expect(config.activeBoxes.count == 1)
    }

    @Test func nextSetCyclesAndWraps() {
        var config = BoxesConfig(sets: [BoxSet(name: "A"), BoxSet(name: "B"), BoxSet(name: "C")])
        #expect(config.activeSetName == "A")
        #expect(config.activateNextSet()?.name == "B")
        #expect(config.activateNextSet()?.name == "C")
        #expect(config.activateNextSet()?.name == "A")
    }

    @Test func nextSetDoesNothingWithFewerThanTwoSets() {
        var none = BoxesConfig()
        #expect(none.activateNextSet() == nil)
        var one = BoxesConfig(sets: [BoxSet(name: "A")])
        #expect(one.activateNextSet() == nil)
    }

    @Test func nextSetNameAvoidsExistingNames() {
        var config = BoxesConfig(boxes: [box("A")])
        #expect(config.nextSetName() == "Set 2")
        config.addSet(named: config.nextSetName())
        #expect(config.nextSetName() == "Set 3")
    }

    @Test func firstSetOnAnEmptyLayoutIsNamedSetOne() {
        #expect(BoxesConfig().nextSetName() == "Set 1")
    }

    @Test func presetsJoinTheActiveSet() {
        var config = BoxesConfig(boxes: [box("Left half")])
        let meeting = config.addSet(named: "Meeting")
        // "Left half" exists only in Default, so Meeting still gets both halves.
        #expect(config.add(.halves) == 2)
        #expect(config.activeBoxes.map(\.name) == ["Left half", "Right half"])
        #expect(config.activeBoxes.allSatisfy { $0.set == meeting.id })
    }

    @Test func setsRoundTripThroughJSON() throws {
        var config = BoxesConfig(boxes: [box("A")])
        let meeting = config.addSet(named: "Meeting")
        config.boxes.append(box("M", set: meeting.id))
        config.nextSetShortcut = KeyCombo(keyCode: 1, modifiers: 6144)
        #expect(try BoxStore.decode(BoxStore.encode(config)) == config)
    }

    @Test func filesWithoutSetsStillLoad() throws {
        let json = #"{"version":1,"boxes":[{"name":"A","rect":{"x":0,"y":0,"w":0.5,"h":1}}]}"#
        let config = try BoxStore.decode(Data(json.utf8))
        #expect(config.sets.isEmpty)
        #expect(config.activeSet == nil)
        #expect(config.boxes[0].set == nil)
        #expect(config.activeBoxes.count == 1)
    }
}
