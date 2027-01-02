import CoreUILogic
import FeatureGalleryApi
import FeatureGalleryImpl
import XCTest

/// The Kotlin app's demos, by name and in its order (its `Demo` enum, which its screenshot test
/// walks).
private let kotlinDemos = [
    "TabTray", "SearchField", "TextField", "TopBar", "StepDots", "Buttons", "Icons", "ToggleGroup",
    "Panels",
    "Playback", "Backdrop", "ServerButtons", "Typography", "DepartureBoard", "Badges",
    "PlaybackChoices", "VhsSpines",
]
private let extraDemos = ["Shelves", "PosterGrid", "TabBars", "Sheets", "CardsAndStatus", "Scenes"]

final class GalleryTests: XCTestCase {
    func testKotlinDemosComeFirstInKotlinOrder() {
        XCTAssertEqual(Demo.allCases.map(\.rawValue), kotlinDemos + extraDemos)
    }

    func testTitlesAreUniqueAndNotEmpty() {
        let titles = Demo.allCases.map(\.title)
        XCTAssertEqual(Set(titles).count, titles.count)
        XCTAssertFalse(titles.contains(""))
        XCTAssertFalse(Demo.allCases.map(\.hint).contains(""))
    }

    func testEveryDemoRoundTripsThroughItsKey() {
        for demo in Demo.allCases {
            XCTAssertEqual(Demo(key: demo.key), demo)
        }
        XCTAssertNil(Demo(key: ComponentDemo(id: "Nothing")))
    }

    func testRowsOfTheList() {
        XCTAssertEqual(galleryButtonsPerRow(window: .expanded), 4)
        XCTAssertEqual(galleryButtonsPerRow(window: .medium), 3)
        XCTAssertEqual(galleryRows([1, 2, 3, 4, 5], of: 4), [[1, 2, 3, 4], [5]])
        XCTAssertEqual(galleryRows([Int](), of: 4), [])
    }

    func testPinKeepsFourDigits() {
        XCTAssertEqual(galleryPinDigits("1a2-345"), "1234")
        XCTAssertNil(galleryPinError(""))
        XCTAssertEqual(galleryPinError("12"), "PINs are 4 digits")
        XCTAssertNil(galleryPinError("1234"))
    }

    func testPickingChangesOnlyThatSetting() {
        let picked = samplePlaybackChoices.picking(.subtitles, id: "10")
        XCTAssertEqual(picked.subtitles?.selected?.short, "English (SRT)")
        XCTAssertEqual(picked.version, samplePlaybackChoices.version)
        XCTAssertEqual(picked.audio, samplePlaybackChoices.audio)
        XCTAssertNil(picked.picking(.subtitles, id: nil).subtitles?.selectedId)
    }

    func testSamePosterForTheSameSeed() {
        let first = ColorPosters.make(seed: 1, width: 40, height: 60)
        XCTAssertEqual(first, ColorPosters.make(seed: 1, width: 40, height: 60))
        XCTAssertNotEqual(first, ColorPosters.make(seed: 4, width: 40, height: 60))
        XCTAssertEqual(first.pixels.count, 40 * 60)
        XCTAssertTrue(first.pixels.allSatisfy { $0 >> 24 == 0xFF })
    }

    func testSampleCardsHaveIdsOfTheirRow() {
        let cards = gallerySampleCards("spot")
        XCTAssertEqual(Set(cards.map(\.id)).count, cards.count)
        XCTAssertTrue(cards.allSatisfy { $0.id.hasPrefix("spot") })
    }

    func testTypeStyleSteps() {
        let style = TypeStyle(font: 0)
        XCTAssertEqual(style.steppingSize(100).sizeDelta, 24)
        XCTAssertEqual(style.steppingLineHeight(-100).lineHeightDelta, -12)
        XCTAssertEqual(style.steppingWeight(-1).weight, galleryWeightNames.count - 1)
        XCTAssertEqual(style.steppingSpacing(3).letterSpacing, 0.03, accuracy: 0.0001)
        XCTAssertEqual(style.steppingSpacing(100).letterSpacing, 0.3, accuracy: 0.0001)
    }

    func testTypeStyleSummaryAndCodeLeaveOutDefaults() {
        XCTAssertEqual(TypeStyle(font: 0).summary(fontName: "Serif"), "Serif")
        XCTAssertEqual(TypeStyle(font: 0).code(fontCode: ".Serif"), "TextSpec(.Serif)")
        let changed = TypeStyle(
            font: 0,
            weight: 4,
            sizeDelta: 2,
            letterSpacing: 0.03,
            lineHeightDelta: -1,
        )
        XCTAssertEqual(
            changed.summary(fontName: "Serif"),
            "Serif · SemiBold · +2sp · +0.03em · lh -1",
        )
        XCTAssertEqual(
            changed.code(fontCode: ".Serif"),
            """
            TextSpec(.Serif, weight: .SemiBold, sizeDelta: 2, letterSpacing: 0.03, \
            lineHeightDelta: -1)
            """,
        )
    }
}
