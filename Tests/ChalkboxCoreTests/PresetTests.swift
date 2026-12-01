import Foundation
import Testing
@testable import ChalkboxCore

@Suite struct PresetTests {
    @Test func everyPresetStaysInsideTheScreen() {
        for preset in LayoutPreset.allCases {
            #expect(!preset.boxes.isEmpty)
            for box in preset.boxes {
                #expect(box.display == .any)
                #expect(box.rect.x >= 0 && box.rect.y >= 0)
                #expect(box.rect.w > 0 && box.rect.h > 0)
                #expect(box.rect.maxX <= 1 + 1e-9 && box.rect.maxY <= 1 + 1e-9)
            }
        }
    }

    @Test func presetsAlignToTheDefaultGrid() {
        let grid = BoxGrid(columns: 12, rows: 12)
        for box in LayoutPreset.allCases.flatMap(\.boxes) {
            #expect(grid.snapped(box.rect).isClose(to: box.rect), "\(box.name)")
        }
    }

    @Test func addingAPresetTwiceAddsNothingTheSecondTime() {
        var config = BoxesConfig()
        #expect(config.add(.quarters) == 4)
        #expect(config.add(.quarters) == 0)
        #expect(config.boxes.count == 4)
    }

    @Test func addingSkipsOnlyMatchingAnyDisplayBoxes() {
        var config = BoxesConfig(boxes: [
            Box(name: "Mine", rect: UnitRect(x: 0, y: 0, w: 0.5, h: 1)),
            Box(name: "Pinned", rect: UnitRect(x: 0.5, y: 0, w: 0.5, h: 1), display: .specific("ABC")),
        ])
        #expect(config.add(.halves) == 1)
        #expect(config.boxes.map(\.name) == ["Mine", "Pinned", "Right half"])
    }

    @Test func newBoxesGetDistinctIds() {
        var config = BoxesConfig()
        for preset in LayoutPreset.allCases { config.add(preset) }
        #expect(Set(config.boxes.map(\.id)).count == config.boxes.count)
    }

    @Test func ultrawideSeedUsesThirds() {
        let names = BoxesConfig.seed(aspectRatio: 3440.0 / 1440).boxes.map(\.name)
        #expect(names == [
            "Left third", "Center third", "Right third",
            "Left two-thirds", "Right two-thirds", "Center half",
        ])
    }

    @Test func laptopSeedUsesHalvesAndQuarters() {
        let names = BoxesConfig.seed(aspectRatio: 1512.0 / 982).boxes.map(\.name)
        #expect(names == [
            "Left half", "Right half", "Full screen",
            "Top left", "Top right", "Bottom left", "Bottom right",
        ])
    }

    @Test func restoreShortcutRoundTripsAndIsOptional() throws {
        var config = BoxesConfig()
        config.restoreShortcut = KeyCombo(keyCode: 51, modifiers: 6144)
        let decoded = try BoxStore.decode(BoxStore.encode(config))
        #expect(decoded.restoreShortcut == config.restoreShortcut)

        let old = try BoxStore.decode(Data(#"{"version":1,"boxes":[]}"#.utf8))
        #expect(old.restoreShortcut == nil)
    }
}
