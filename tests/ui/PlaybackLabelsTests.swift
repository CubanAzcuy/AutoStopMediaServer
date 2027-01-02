import CoreUILogic
import Foundation
import SdkApi
import XCTest

private let locale = Locale(identifier: "en_US")

final class PlaybackLabelsTests: XCTestCase {
    func testLanguageNames() {
        XCTAssertEqual(languageName("eng", locale: locale), "English")
        XCTAssertEqual(languageName("jpn", locale: locale), "Japanese")
        XCTAssertEqual(languageName("fre", locale: locale), "French")
        XCTAssertEqual(languageName("ger", locale: locale), "German")
        XCTAssertNil(languageName("und", locale: locale))
        XCTAssertNil(languageName("", locale: locale))
        XCTAssertNil(languageName(nil, locale: locale))
    }

    func testVersionAudioAndSubtitleWording() {
        let video = VideoTrack(
            id: "0",
            codec: "hevc",
            width: 3840,
            height: 2160,
            range: .dolbyVision,
            dolbyVision: DolbyVision(profile: 8),
        )
        let audio = AudioTrack(
            id: "1",
            language: "eng",
            title: "Commentary",
            codec: "truehd",
            channels: 8,
            layout: "7.1",
            spatial: .dolbyAtmos,
            isDefault: true,
        )
        let plain = AudioTrack(id: "2", title: "English - DTS - 5.1", codec: "dts", channels: 6)
        let subtitle = SubtitleTrack(
            id: "3",
            language: "eng",
            title: "SDH",
            codec: "pgssub",
            isForced: true,
            isExternal: true,
        )
        let version = MediaVersion(
            id: "v",
            name: "Remux",
            container: "mkv",
            bitrateBps: 61_700_000,
            video: video,
            audio: [audio, plain],
            subtitles: [subtitle],
        )
        let choices = playbackChoicesOf(
            versions: [version],
            versionId: "v",
            audioId: "1",
            subtitleId: nil,
            locale: locale,
        )
        XCTAssertEqual(choices.version?.selected?.short, "4K Dolby Vision P8 (HEVC)")
        XCTAssertEqual(choices.version?.selected?.detail, "Remux · MKV · 62 Mbps")
        XCTAssertFalse(choices.version?.changeable ?? true)
        XCTAssertEqual(
            choices.audio?.options.map(\.short),
            ["English (TrueHD 7.1 Atmos)", "English - DTS - 5.1 (DTS 5.1)"],
        )
        XCTAssertEqual(choices.audio?.options.first?.detail, "Commentary · Default")
        XCTAssertEqual(choices.subtitles?.selected?.short, "Off")
        XCTAssertEqual(choices.subtitles?.options.last?.short, "English Forced (PGS)")
        XCTAssertEqual(choices.subtitles?.options.last?.detail, "SDH · External")
        XCTAssertEqual(choices.settings, [.version, .audio, .subtitles])
    }

    func testNothingToPickFromIsLeftOut() {
        let choices = playbackChoicesOf(
            versions: [],
            versionId: nil,
            audioId: nil,
            subtitleId: nil,
        )
        XCTAssertEqual(choices.settings, [])
        XCTAssertFalse(choices.hasPick)
    }
}
