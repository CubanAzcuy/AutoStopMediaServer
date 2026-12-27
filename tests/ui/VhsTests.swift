import CoreUILogic
import SdkApi
import XCTest

final class VhsTests: XCTestCase {
    func testInkTurnsBlackOnLightSpines() {
        XCTAssertFalse(spineTakesBlackInk(color: 0x1E3A8A))
        XCTAssertFalse(spineTakesBlackInk(color: 0x151515))
        XCTAssertFalse(spineTakesBlackInk(color: 0x000000))
        XCTAssertTrue(spineTakesBlackInk(color: 0xFFFFFF))
        XCTAssertTrue(spineTakesBlackInk(color: 0xE8D86A))
        // A rental case is white paper.
        XCTAssertTrue(spineTakesBlackInk(color: nil))
    }

    /// The expected bars are what Kotlin's barcode draws (java.util.Random on the title's hash, a unit of 1).
    func testTheBarcodeIsTheKotlinApps() {
        XCTAssertEqual(barcodeBars(seed: "Batman", height: 60), bars((0, 1), (2, 1), (4, 2), (22, 1), (24, 2), (27, 2), (30, 2), (33, 3),
                                                                     (40, 3), (48, 2), (51, 1)))
        XCTAssertEqual(barcodeBars(seed: "Élite", height: 60), bars((0, 3), (7, 2), (19, 1), (21, 2), (29, 2), (35, 3), (39, 1), (41, 1),
                                                                    (54, 3), (58, 1)))
        XCTAssertEqual(barcodeBars(seed: "The Long Harbour", height: 60),
                       bars((0, 2), (3, 3), (7, 2), (15, 2), (18, 3), (26, 1), (31, 1), (39, 2), (42, 2), (47, 2), (50, 3), (54, 1),
                            (56, 3)))
        XCTAssertEqual(barcodeBars(seed: "Batman", height: 0), [])
    }

    func testTheRailNeedsRoomForAllItsLetters() {
        XCTAssertEqual(railHeight, 432)
        XCTAssertTrue(vhsRailFits(windowHeight: 540, top: 72, bottomInset: 0))
        XCTAssertFalse(vhsRailFits(windowHeight: 500, top: 72, bottomInset: 24))
    }

    func testBadges() {
        var item = MediaItem(id: "1", name: "One", year: nil, type: .movie, libraryId: nil)
        XCTAssertEqual(badgesOf(item), [])
        item.officialRating = "PG-13"
        item.versions = [MediaVersion(id: "v", name: "4K", video: VideoTrack(id: "0", codec: "hevc", resolution: .uhd4K, range: .dolbyVision,
                                                                 dolbyVision: DolbyVision(profile: 8)))]
        XCTAssertEqual(badgesOf(item), [.ageRating("PG-13"), .quality(.uhd4K), .hdr(.dolbyVision, dolbyVisionProfile: 8)])
        item.officialRating = nil
        item.versions = [MediaVersion(id: "v", name: "4K", video: VideoTrack(id: "0", codec: "h264", resolution: .unknown))]
        XCTAssertEqual(badgesOf(item), [])
    }

    private func bars(_ values: (Double, Double)...) -> [BarcodeBar] {
        values.map { BarcodeBar(top: $0.0, height: $0.1) }
    }
}
