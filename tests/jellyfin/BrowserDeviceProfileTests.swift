import XCTest

@testable import SdkJellyfin

/// The answers below are assumed, as such browsers are said to give them; none was measured.
enum MadeBrowser {
    private static let common: [String] = [
        [
            Question.h264, Question.h264Level51, Question.h264Level52, Question.aac, Question.heAac,
            Question.mp3Named, Question.flac,
        ],
        Question.hevc, Question.hevcMain41, Question.hevcMain10Levels.flatMap { $0.types },
    ]
    .flatMap { $0 }

    /// Chrome on a Mac: Matroska, no Dolby sound, AV1.
    static let chrome = JellyfinBrowser(
        userAgent:
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
            + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
        plays: Set(
            common + [Question.mkv, Question.opus, Question.vp8, Question.vp9, Question.h264High10]
                + Question.av1
        ),
        speakers: 2,
    )

    /// Safari on a Mac: no Matroska, Dolby sound and Dolby Vision, no AV1.
    static let safari = JellyfinBrowser(
        userAgent:
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
            + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Safari/605.1.15",
        plays: Set(
            common + [
                Question.ac3, Question.eac3, Question.ac3InHlsApple, Question.hlsApple,
                Question.dolbyVision5,
                Question.dolbyVision8, Question.alac, Question.opusInCaf,
            ]
        ),
        speakers: 6,
    )
}

private struct MadeFile {
    var name: String
    var container: String
    var video: String
    var audio: String
    var profile = "high"
    var level = 41
    var range = "SDR"
    var tag = ""
}

/// What Jellyfin does with a profile, cut down to what these files need: the file as it is, else
/// the picture copied into the stream, else converted. Not the server's own code.
private func way(_ file: MadeFile, _ profile: DeviceProfile) -> String {
    let meets = profile.codecProfiles.filter { $0.type == "Video" && $0.codec == file.video }
        .flatMap(\.conditions)
    func holds(_ condition: ProfileCondition, range: String) -> Bool {
        switch condition.property {
            case "VideoProfile":
                condition.value.split(separator: "|").contains(Substring(file.profile))
            case "VideoRangeType": condition.value.split(separator: "|").contains(Substring(range))
            case "VideoLevel": file.level <= Int(condition.value)!
            case "VideoCodecTag":
                condition.value.split(separator: "|").contains(Substring(file.tag))
            default: true
        }
    }
    let asItIs =
        profile.directPlayProfiles.contains {
            $0.container.split(separator: ",").contains(Substring(file.container))
                && $0.videoCodec.split(separator: ",").contains(Substring(file.video))
                && $0.audioCodec.split(separator: ",").contains(Substring(file.audio))
        } && meets.allSatisfy { holds($0, range: file.range) }
    if asItIs { return "Direct" }
    // The server copies Dolby Vision that lies over HDR10 for a player of HDR10
    // (`CanStreamCopyVideo`).
    let carried = file.range == "DOVIWithHDR10" ? "HDR10" : file.range
    let copied =
        profile.transcodingProfiles.contains {
            $0.videoCodec.split(separator: ",").contains(Substring(file.video))
        }
        && meets.allSatisfy { $0.property == "VideoCodecTag" || holds($0, range: carried) }
    return copied ? "Repackaged" : "Converted"
}

final class BrowserDeviceProfileTests: XCTestCase {
    func testTheBrowsersNames() {
        XCTAssertEqual(MadeBrowser.chrome.name, "Chrome")
        XCTAssertEqual(MadeBrowser.safari.name, "Safari")
    }

    func testWhichBrowserItIs() {
        let chrome = BrowserKind(userAgent: MadeBrowser.chrome.userAgent, touchPoints: 0)
        XCTAssertEqual(
            [chrome.chrome, chrome.safari, chrome.mac, chrome.mobile],
            [true, false, true, false],
        )
        XCTAssertEqual(chrome.version, 131)
        let safari = BrowserKind(userAgent: MadeBrowser.safari.userAgent, touchPoints: 0)
        XCTAssertEqual(
            [safari.chrome, safari.safari, safari.mac, safari.iOS],
            [false, true, true, false],
        )
        XCTAssertEqual(safari.version, 18)
        XCTAssertTrue(
            BrowserKind(userAgent: MadeBrowser.safari.userAgent, touchPoints: 5).iOS,
            "an iPad says it is a Mac",
        )
        let edge = BrowserKind(
            userAgent: MadeBrowser.chrome.userAgent + " Edg/131.0",
            touchPoints: 0,
        )
        XCTAssertEqual([edge.edge, edge.chrome], [true, false])
    }

    /// A file and how it reaches each browser.
    private struct Reaches {
        let file: MadeFile
        let chrome: String
        let safari: String
    }

    /// Each file, and how it reaches Chrome and Safari. The profile is jellyfin-web's, so its
    /// website goes the same way, but for what is noted.
    func testWhereKnownFilesGo() {
        let files = [
            // The container, the picture and the sound are all taken.
            Reaches(
                file: MadeFile(
                    name: "H.264 AAC mp4",
                    container: "mp4",
                    video: "h264",
                    audio: "aac",
                ),
                chrome: "Direct",
                safari: "Direct",
            ),
            // Chrome takes Matroska but no AC3: the picture is copied, the sound converted. Safari
            // takes no Matroska.
            Reaches(
                file: MadeFile(
                    name: "H.264 AC3 mkv",
                    container: "mkv",
                    video: "h264",
                    audio: "ac3",
                ),
                chrome: "Repackaged",
                safari: "Repackaged",
            ),
            Reaches(
                file: MadeFile(
                    name: "H.264 AAC mkv",
                    container: "mkv",
                    video: "h264",
                    audio: "aac",
                ),
                chrome: "Direct",
                safari: "Repackaged",
            ),
            // Safari wants the tag "hvc1" of a file it plays itself.
            Reaches(
                file: MadeFile(
                    name: "HEVC HDR10 mkv",
                    container: "mkv",
                    video: "hevc",
                    audio: "aac",
                    profile: "main 10",
                    level: 153,
                    range: "HDR10",
                ),
                chrome: "Direct",
                safari: "Repackaged",
            ),
            Reaches(
                file: MadeFile(
                    name: "HEVC HDR10 mp4",
                    container: "mp4",
                    video: "hevc",
                    audio: "aac",
                    profile: "main 10",
                    level: 153,
                    range: "HDR10",
                    tag: "hev1",
                ),
                chrome: "Direct",
                safari: "Repackaged",
            ),
            // Chrome is told no Dolby Vision: the server copies the HDR10 picture under it.
            Reaches(
                file: MadeFile(
                    name: "HEVC Dolby Vision 8.1 mkv",
                    container: "mkv",
                    video: "hevc",
                    audio: "aac",
                    profile: "main 10",
                    level: 153,
                    range: "DOVIWithHDR10",
                ),
                chrome: "Repackaged",
                safari: "Repackaged",
            ),
            // Dolby Vision with nothing under it: only Safari.
            Reaches(
                file: MadeFile(
                    name: "HEVC Dolby Vision 5 mp4",
                    container: "mp4",
                    video: "hevc",
                    audio: "aac",
                    profile: "main 10",
                    level: 153,
                    range: "DOVI",
                    tag: "dvh1",
                ),
                chrome: "Converted",
                safari: "Direct",
            ),
            Reaches(
                file: MadeFile(
                    name: "AV1 mp4",
                    container: "mp4",
                    video: "av1",
                    audio: "aac",
                    profile: "main",
                    level: 13,
                ),
                chrome: "Direct",
                safari: "Converted",
            ),
        ]
        for reaches in files {
            let file = reaches.file
            XCTAssertEqual(
                way(file, browserProfile(MadeBrowser.chrome)),
                reaches.chrome,
                "\(file.name) in Chrome",
            )
            XCTAssertEqual(
                way(file, browserProfile(MadeBrowser.safari)),
                reaches.safari,
                "\(file.name) in Safari",
            )
        }
    }

    func testTheProfileAsJellyfinsWebClientSendsIt() {
        let profile = deviceProfile(.browser(MadeBrowser.chrome))
        XCTAssertEqual(
            profile.directPlayProfiles.map(\.container),
            ["webm", "mp4,m4v", "mkv", "mov", "hls", "hls"],
        )
        XCTAssertEqual(profile.transcodingProfiles.map(\.container), ["mp4", "ts"])
        XCTAssertEqual(profile.transcodingProfiles[0].videoCodec, "av1,hevc,h264,vp9")
        XCTAssertEqual(profile.transcodingProfiles[0].audioCodec, "aac,mp2,opus,flac")
        XCTAssertEqual(
            profile.transcodingProfiles[0].conditions,
            [],
            "no size or bitrate of our own",
        )
        XCTAssertEqual(
            profile.subtitleProfiles.map { "\($0.format) \($0.method)" },
            ["vtt External", "pgssub External"],
        )
        XCTAssertTrue(
            profile.codecProfiles.contains {
                $0.type == "VideoAudio" && $0.codec == nil
                    && $0.conditions.map(\.property) == ["IsSecondaryAudio"]
            }
        )
    }

    func testSafarisOpusIsStereo() {
        let profile = browserProfile(MadeBrowser.safari)
        let opus = profile.transcodingProfiles.filter { $0.audioCodec == "opus" }
        XCTAssertFalse(opus.isEmpty)
        XCTAssertEqual(opus[0].applyConditions.map(\.value), ["2"])
        XCTAssertFalse(profile.transcodingProfiles[0].audioCodec.contains("opus"))
    }
}
