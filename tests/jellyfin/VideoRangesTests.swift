import XCTest

@testable import SdkJellyfin

final class VideoRangesTests: XCTestCase {
    func testAnSdrScreenTakesOnlyWhatIsSdr() {
        XCTAssertEqual(videoRanges([], dolbyVision: false), ["SDR", "DOVIWithSDR"])
    }

    func testAnHdr10ScreenAlsoTakesDolbyVisionWithAnHdr10Base() {
        XCTAssertEqual(
            videoRanges([.hdr10], dolbyVision: false),
            ["SDR", "DOVIWithSDR", "HDR10", "DOVIWithHDR10"],
        )
    }

    func testADolbyVisionScreenTakesEveryDolbyVision() {
        XCTAssertEqual(
            videoRanges([.hdr10, .dolbyVision], dolbyVision: true),
            [
                "SDR", "DOVIWithSDR", "HDR10", "DOVIWithHDR10", "DOVIWithHLG", "DOVIWithHDR10Plus",
                "DOVI", "DOVIWithEL",
                "DOVIWithELHDR10Plus",
            ],
        )
    }

    func testTheProfileSaysWhatTheBoxDecodes() {
        let profile = deviceProfile(
            JellyfinCapabilities(
                videoDecoders: [
                    JellyfinVideoDecoder(
                        codec: "hevc",
                        maxWidth: 3840,
                        maxHeight: 2160,
                        profiles: ["main", "main 10"],
                        maxLevel: 153,
                    ),
                    JellyfinVideoDecoder(codec: "h264", profiles: ["high"]),
                ],
                audioCodecs: ["aac", "ac3"],
                passthroughCodecs: ["ac3", "truehd"],
            )
        )
        XCTAssertEqual(profile.directPlayProfiles[0].videoCodec, "hevc,h264")
        XCTAssertTrue(profile.directPlayProfiles[0].audioCodec.hasSuffix("pcm_f32le,truehd"))
        XCTAssertEqual(profile.transcodingProfiles[0].videoCodec, "hevc,h264")
        XCTAssertEqual(profile.transcodingProfiles[0].audioCodec, "ac3,aac")
        XCTAssertEqual(
            profile.codecProfiles[0].conditions.map(\.property),
            ["Width", "Height", "VideoProfile", "VideoLevel", "VideoRangeType"],
        )
        XCTAssertEqual(profile.codecProfiles[0].conditions[2].value, "main|main 10")
        XCTAssertEqual(profile.codecProfiles[1].conditions[0].value, "high|constrained high")
    }

    func testABlurhashGivesItsAverageColour() {
        XCTAssertEqual("LEHV6nWB2yk8".blurHashAverage(), 0x979695)
        XCTAssertNil("LE".blurHashAverage())
        XCTAssertNil("LE\"\"\"\"".blurHashAverage())
    }
}
