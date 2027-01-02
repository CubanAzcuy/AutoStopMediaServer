import CoreUILogic
import XCTest

/// What keeps work small on a slow box: the glass's small copy, the picture cache's limit, the
/// scene's drawing steps.
final class SpeedTests: XCTestCase {
    func testShrunkKeepsTheShapeAndLeavesSmallPicturesAlone() {
        let wide = PixelImage(
            width: 1920,
            height: 1080,
            pixels: [UInt32](repeating: 0xFF33_6699, count: 1920 * 1080),
        )
        let copy = wide.shrunk(longSide: 480)
        XCTAssertEqual([copy.width, copy.height], [480, 270])
        XCTAssertTrue(copy.pixels.allSatisfy { $0 == 0xFF33_6699 })
        let tall = PixelImage(
            width: 1080,
            height: 1920,
            pixels: [UInt32](repeating: 1, count: 1080 * 1920),
        )
        .shrunk(longSide: 480)
        XCTAssertEqual([tall.width, tall.height], [270, 480])
        let small = PixelImage(width: 3, height: 2, pixels: [1, 2, 3, 4, 5, 6])
        XCTAssertEqual(small.shrunk(longSide: 480), small)
    }

    func testSizedCacheDropsTheOnesUsedLongestAgo() {
        var cache = SizedCache<Int>(maxCost: 10)
        cache.insert(1, for: "one", cost: 4)
        cache.insert(2, for: "two", cost: 4)
        XCTAssertEqual(cache["one"], 1)
        cache.insert(3, for: "three", cost: 4)
        XCTAssertNil(cache["two"])
        XCTAssertEqual(cache["one"], 1)
        XCTAssertEqual(cache["three"], 3)
        cache.insert(4, for: "one", cost: 6)  // replaced, not counted twice
        XCTAssertEqual(cache["three"], 3)
        XCTAssertEqual(cache["one"], 4)
        cache.insert(5, for: "huge", cost: 11)
        XCTAssertNil(cache["huge"])
        cache.removeAll()
        XCTAssertNil(cache["one"])
    }

    func testPaintScriptHasEveryPartOfTheSceneInPixels() {
        let scene = GeometricScene.generate(seed: 7, palette: .purple)
        let words = scene.paintScript(width: 1440, height: 810).split(separator: " ")
            .map(String.init)
        XCTAssertEqual(words.first, "linear")
        XCTAssertEqual(words.filter { $0 == "glow" }.count, scene.glows.count)
        XCTAssertEqual(
            words.filter { $0 == "turn" }.count,
            scene.lines.count + scene.shapes.count + scene.links.count,
        )
        XCTAssertEqual(words.filter { $0 == "turn" }.count, words.filter { $0 == "back" }.count)
        XCTAssertEqual(
            words.filter { $0 == "path" }.count,
            scene.shapes.filter { $0.kind == .polygon }.count,
        )
        let rects =
            scene.lines.count + scene.links.count + scene.stars.count
            + scene.shapes.filter { $0.kind != .polygon }.count
        XCTAssertEqual(words.filter { $0 == "rect" }.count, rects)
        // The first star, a dot of 2.2 dp: a dp is a pixel at this size.
        let star = words.lastIndex(of: "rect")!
        let left = Float(words[star + 1])!
        let right = Float(words[star + 3])!
        XCTAssertEqual(right - left, 4.4, accuracy: 0.001)
    }
}
