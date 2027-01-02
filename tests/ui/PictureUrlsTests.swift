import CoreUILogic
import XCTest

final class PictureUrlsTests: XCTestCase {
    func testAJellyfinPictureCoversItsCard() {
        XCTAssertEqual(
            sizedPictureUrl("http://media.example:8096/Items/abc/Images/Primary?tag=t1", .poster),
            "http://media.example:8096/Items/abc/Images/Primary?tag=t1&fillWidth=400&fillHeight=600",
        )
        XCTAssertEqual(
            sizedPictureUrl("http://media.example/jellyfin/Items/abc/Images/Backdrop", .backdrop),
            "http://media.example/jellyfin/Items/abc/Images/Backdrop?fillWidth=1440&fillHeight=810",
        )
    }

    func testAJellyfinLogoIsFittedNotCut() {
        XCTAssertEqual(
            sizedPictureUrl("http://media.example/Items/abc/Images/Logo?tag=l", .logo),
            "http://media.example/Items/abc/Images/Logo?tag=l&maxWidth=400&maxHeight=200",
        )
    }

    func testAPlexPictureGoesThroughTheTranscoder() {
        XCTAssertEqual(
            sizedPictureUrl("https://media.example:32400/library/metadata/12/thumb/345", .poster),
            "https://media.example:32400/photo/:/transcode?width=400&height=600&minSize=1&upscale=0"
                + "&url=%2Flibrary%2Fmetadata%2F12%2Fthumb%2F345",
        )
        XCTAssertEqual(
            sizedPictureUrl("https://media.example/library/metadata/12/clearLogo/3", .logo),
            "https://media.example/photo/:/transcode?width=400&height=200&minSize=0&upscale=0&format=png"
                + "&url=%2Flibrary%2Fmetadata%2F12%2FclearLogo%2F3",
        )
    }

    func testATapesPictureIsSharpOnItsWidestSpineAndNoPoster() {
        let window = vhsCouchSpineWidth * vhsDeskScale * 0.8
        XCTAssertGreaterThanOrEqual(Double(PictureSize.spine.width), window * 3)
        XCTAssertLessThan(PictureSize.spine.width, PictureSize.poster.width / 2)
    }

    func testAnyOtherAddressStaysAsItIs() {
        XCTAssertEqual(
            sizedPictureUrl("https://pictures.example/people/a.jpg", .poster),
            "https://pictures.example/people/a.jpg",
        )
        XCTAssertEqual(sizedPictureUrl("poster", .wide), "poster")
        XCTAssertNil(sizedPictureUrl(nil, .wide))
    }

    func testPlayerClockAndLengths() {
        XCTAssertEqual(hoursAndMinutes(.seconds(7800)), "2h 10m")
        XCTAssertEqual(hoursAndMinutes(.seconds(3240)), "54m")
        XCTAssertNil(hoursAndMinutes(.seconds(59)))
        XCTAssertEqual(clock(.seconds(3730)), "1:02:10")
        XCTAssertEqual(clock(.seconds(425)), "7:05")
        XCTAssertEqual(clock(.seconds(-3)), "0:00")
    }
}
