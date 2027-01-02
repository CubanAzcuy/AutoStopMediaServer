import CoreUILogic
import XCTest

/// The drawn background's layout and the departure board's numbers. The random numbers and the
/// scenes' values were printed by the Kotlin app's own code.
final class ScenesTests: XCTestCase {
    func testTheSameRandomNumbersAsKotlin() {
        var random = KotlinRandom(seed: 1)
        var again = KotlinRandom(seed: 1)
        for _ in 0..<100 {
            let value = random.nextInt(3, 7)
            XCTAssertEqual(value, again.nextInt(3, 7))
            XCTAssertTrue((3..<7).contains(value))
            XCTAssertTrue((0..<1).contains(random.nextFloat()))
            _ = again.nextFloat()
        }
    }

    func testASceneIsTheKotlinAppsForItsSeed() {
        let scene = GeometricScene.generate(seed: 1, palette: Self.numbered)
        XCTAssertEqual(scene.angle, 185.65184, accuracy: 0.0001)
        XCTAssertEqual(scene.base, [3, 1, 2])
        XCTAssertEqual(
            [
                scene.glows.count, scene.lines.count, scene.shapes.count, scene.stars.count,
                scene.links.count,
            ],
            [3, 16, 12, 21, 20],
        )
        XCTAssertEqual(scene.starColor, 20)
        assert(scene.glows[0].center, 0.6433261, 0.87724733)
        XCTAssertEqual(scene.glows[0].radius, 0.569723, accuracy: 0.000001)
        XCTAssertEqual(scene.glows[0].color.rgb, 16)
        XCTAssertEqual(scene.glows[0].color.alpha, 0.32793373, accuracy: 0.000001)
        assert(scene.lines[0].from, 0.35747248, 0.6346676)
        assert(scene.lines[0].to, 0.5668754, 0.4294663)
        assert(scene.lines[15].to, 1.1, 0.9520428)
        XCTAssertEqual(scene.lines[15].width, 1.9029946, accuracy: 0.000001)
        let shape = scene.shapes[11]
        XCTAssertEqual(shape.kind, .ring)
        assert(shape.center, 0.5914005, 0.87510246)
        XCTAssertEqual(shape.size, 0.08709811, accuracy: 0.000001)
        XCTAssertEqual(shape.sides, 4)
        XCTAssertEqual(shape.rotation, 7.378521, accuracy: 0.0001)
        XCTAssertEqual(shape.color.rgb, 11)
        XCTAssertFalse(shape.filled)
        XCTAssertEqual(
            scene.links.map { [$0.from, $0.to] },
            [
                [0, 1], [0, 8], [2, 16], [2, 5], [3, 11], [3, 12], [4, 6], [7, 18], [1, 8],
                [9, 13], [8, 9], [5, 10], [11, 12],
                [12, 17], [0, 13], [1, 14], [15, 16], [6, 18], [17, 19], [19, 20],
            ],
        )
        assert(scene.stars[20], 0.5471417, 0.92602897)
    }

    func testANegativeSeedToo() {
        let scene = GeometricScene.generate(seed: -123_456_789, palette: Self.numbered)
        XCTAssertEqual(scene.angle, 238.21121, accuracy: 0.0001)
        XCTAssertEqual(
            [
                scene.glows.count, scene.lines.count, scene.shapes.count, scene.stars.count,
                scene.links.count,
            ],
            [4, 14, 17, 20, 18],
        )
        XCTAssertEqual(scene.shapes[16].kind, .circle)
        XCTAssertTrue(scene.shapes[16].filled)
        assert(scene.stars[19], 0.18998814, 0.15769273)
    }

    func testAnotherPaletteRecoloursTheSameLayout() {
        let purple = GeometricScene.generate(seed: 42, palette: .purple)
        let plex = GeometricScene.generate(seed: 42, palette: .plex)
        XCTAssertEqual(purple.stars, plex.stars)
        XCTAssertEqual(purple.links, plex.links)
        XCTAssertEqual(purple.shapes.map(\.center), plex.shapes.map(\.center))
        XCTAssertEqual(plex.base, ScenePalette.plex.base)
        XCTAssertEqual(Set(purple.base), Set(ScenePalette.purple.base))
        XCTAssertTrue(plex.shapes.allSatisfy { ScenePalette.plex.shapes.contains($0.color.rgb) })
    }

    func testTheBoardHoldsAWholeNumberOfTiles() {
        let flap = BoardLayout(width: 760, style: .flap, wideCells: true, labelCells: 3)
        XCTAssertEqual(flap.scale, 1)
        XCTAssertEqual(flap.rowCells, 18)
        XCTAssertEqual(flap.destinationCells, 15)
        XCTAssertEqual(flap.width, 760 - (687 - 18 * 36.6), accuracy: 0.0001)
        let led = BoardLayout(width: 380, style: .led, wideCells: true, labelCells: 3)
        XCTAssertEqual(led.rowCells, 22)
        XCTAssertEqual(led.destinationCells, 18)
        XCTAssertLessThanOrEqual(led.width, 380)
    }

    func testBoardSizesAndStyles() {
        XCTAssertEqual(BoardSize.small.maxWidth, 420)
        XCTAssertEqual(BoardSize.medium.maxWidth, 560)
        XCTAssertEqual(BoardSize.large.maxWidth, 760)
        XCTAssertNil(BoardSize.fill.maxWidth)
        XCTAssertEqual(BoardStyle.from(code: "led"), .led)
        XCTAssertEqual(BoardStyle.from(code: nil), .flap)
        XCTAssertEqual(BoardStyle.from(code: "other"), .flap)
    }

    func testAChangedCellSpinsTwiceAndLands() {
        XCTAssertEqual(Flaps.sequence(from: "A", to: "A"), [])
        XCTAssertEqual(Flaps.sequence(from: "A", to: "B", pick: { _ in 2 }), ["C", "C", "B"])
        XCTAssertEqual(Flaps.sequence(from: " ", to: "映", pick: { _ in 0 }), ["ア", "ア", "映"])
        XCTAssertEqual(Flaps.sequence(from: "映", to: " ", pick: { _ in 1 }), ["イ", "イ", " "])
    }

    func testCellsAreCutOffOrBlank() {
        XCTAssertEqual(Flaps.cells("ABC", count: 2), ["A", "B"])
        XCTAssertEqual(Flaps.cells("A", count: 3), ["A", " ", " "])
        XCTAssertEqual(Flaps.cells("A", count: 0), [])
    }

    func testCellsLandLeftToRight() {
        XCTAssertEqual(Flaps.landingMillis(cell: 0), 375)
        XCTAssertEqual(Flaps.landingMillis(cell: 10), 825)
        XCTAssertEqual(Flaps.phraseMillis, 2800)
    }

    /// The palette the Kotlin values were printed with: its colours are numbers that say which was
    /// picked.
    private static let numbered = ScenePalette(
        base: [1, 2, 3],
        shapes: Array(10...17),
        star: 20,
        otherStar: 21,
    )

    private func assert(
        _ point: ScenePoint,
        _ x: Float,
        _ y: Float,
        file: StaticString = #filePath,
        line: UInt = #line,
    ) {
        XCTAssertEqual(point.x, x, accuracy: 0.000001, file: file, line: line)
        XCTAssertEqual(point.y, y, accuracy: 0.000001, file: file, line: line)
    }
}
