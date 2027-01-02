import DataLibraryApi
import SdkApi
import XCTest

final class PicksTests: XCTestCase {
    func testPicksFollowTheLanguageIntoAnotherVersion() {
        let hdVersion = MediaVersion(
            id: "hd",
            name: "1080p",
            audio: [
                AudioTrack(id: "1", language: "eng", isDefault: true),
                AudioTrack(id: "2", language: "jpn"),
            ],
            subtitles: [SubtitleTrack(id: "3", language: "eng")],
        )
        let uhd = MediaVersion(
            id: "uhd",
            name: "4K",
            audio: [
                AudioTrack(id: "7", language: "jpn"),
                AudioTrack(id: "8", language: "eng", isDefault: true),
            ],
            subtitles: [SubtitleTrack(id: "9", language: "eng")],
        )
        let choice = choiceOf([hdVersion], versionId: "hd", audioId: "2", subtitleId: "3")
        XCTAssertEqual(
            choice,
            ItemChoice(
                versionId: "hd",
                audioId: "2",
                audioLanguage: "jpn",
                subtitleId: "3",
                subtitleLanguage: "eng",
            ),
        )
        XCTAssertEqual(
            choice.picksFor([hdVersion, uhd]),
            Picks(versionId: "hd", audioId: "2", subtitleId: "3"),
        )
        // The file's gone: the first version, same languages.
        XCTAssertEqual(
            choice.picksFor([uhd]),
            Picks(versionId: "uhd", audioId: "7", subtitleId: "9"),
        )
        // Subtitles turned off stay off; nothing saved: the server's defaults.
        var off = choice
        off.subtitleId = nil
        off.subtitleLanguage = nil
        XCTAssertEqual(
            off.picksFor([uhd]),
            Picks(versionId: "uhd", audioId: "7", subtitleId: nil),
        )
        XCTAssertEqual(
            ItemChoice?.none.picksFor([hdVersion]),
            Picks(versionId: "hd", audioId: "1", subtitleId: nil),
        )
        XCTAssertEqual(choice.picksFor([]), Picks(versionId: nil, audioId: nil, subtitleId: nil))
    }
}
