@testable import SdkJellyfin
import XCTest

final class DeviceProfileTests: XCTestCase {
    private let avc = DeviceFormats.Decoder(mimeType: "video/avc", maxWidth: 4096, maxHeight: 2304,
                                            profiles: [.init(profile: 0x08, level: 0x10000)])
    private let hevc = DeviceFormats.Decoder(mimeType: "video/hevc", maxWidth: 3840, maxHeight: 2160,
                                             profiles: [.init(profile: 0x01, level: 0x10000), .init(profile: 0x1000, level: 0x10000)])
    private let aac = DeviceFormats.Decoder(mimeType: "audio/mp4a-latm")

    func testADeviceWithHevcTakesItAndAsksForHevcStreams() {
        let capabilities = JellyfinCapabilities(DeviceFormats(decoders: [avc, hevc, aac]))
        XCTAssertEqual(capabilities.videoDecoders, [
            JellyfinVideoDecoder(codec: "h264", maxWidth: 4096, maxHeight: 2304, profiles: ["high"], maxLevel: 52),
            JellyfinVideoDecoder(codec: "hevc", maxWidth: 3840, maxHeight: 2160, profiles: ["main", "main 10"], maxLevel: 153),
        ])
        let profile = deviceProfile(capabilities)
        XCTAssertEqual(profile.directPlayProfiles[0].videoCodec, "h264,hevc")
        XCTAssertEqual(profile.transcodingProfiles[0].videoCodec, "hevc,h264")
    }

    func testADeviceWithoutHevcInHardwareGetsH264() {
        var software = hevc
        software.isHardware = false
        for decoders in [[avc, aac], [avc, software, aac]] {
            let profile = deviceProfile(JellyfinCapabilities(DeviceFormats(decoders: decoders)))
            XCTAssertEqual(profile.directPlayProfiles[0].videoCodec, "h264")
            XCTAssertEqual(profile.transcodingProfiles[0].videoCodec, "h264")
        }
    }

    func testTheBestDecoderOfACodecCounts() {
        var software = avc
        software.isHardware = false
        software.maxHeight = 8000
        XCTAssertEqual(JellyfinCapabilities(DeviceFormats(decoders: [software, avc])).videoDecoders.map(\.maxHeight), [2304])
    }

    func testHdrOnlyOnAScreenThatShowsIt() {
        let dolby = DeviceFormats.Decoder(mimeType: "video/dolby-vision")
        let sdr = deviceProfile(JellyfinCapabilities(DeviceFormats(decoders: [hevc, dolby])))
        XCTAssertEqual(sdr.codecProfiles[0].conditions.last?.value, "SDR|DOVIWithSDR")
        let hdr = deviceProfile(JellyfinCapabilities(DeviceFormats(decoders: [hevc], hdrTypes: [.hdr10])))
        XCTAssertEqual(hdr.codecProfiles[0].conditions.last?.value, "SDR|DOVIWithSDR|HDR10|DOVIWithHDR10")
        let vision = deviceProfile(JellyfinCapabilities(DeviceFormats(decoders: [hevc, dolby], hdrTypes: [.dolbyVision])))
        XCTAssertEqual(vision.codecProfiles[0].conditions.last?.value.contains("DOVI|DOVIWithEL"), true)
    }

    /// What a web page sends: no file is played, H.264 is copied into the stream where the rest of the file isn't playable.
    func testAPlayerOfStreamsOnly() {
        let profile = deviceProfile(JellyfinCapabilities(
            videoDecoders: [JellyfinVideoDecoder(codec: "h264", profiles: ["high"], maxLevel: 52, maxBitDepth: 8)], audioCodecs: ["aac"],
            containers: [], drawsPictureSubtitles: false, takesHevcStreams: false, textSubtitleFormats: ["vtt", "srt"],
            playsDolbyVisionFiles: false))
        XCTAssertEqual(profile.directPlayProfiles.count, 0)
        XCTAssertEqual(profile.transcodingProfiles[0].videoCodec, "h264")
        XCTAssertEqual(profile.transcodingProfiles[0].audioCodec, "aac")
        XCTAssertEqual(profile.codecProfiles[0].conditions.map(\.property), ["VideoProfile", "VideoLevel", "VideoBitDepth", "VideoRangeType"])
        XCTAssertEqual(profile.codecProfiles[0].conditions.last?.value, "SDR")
        XCTAssertEqual(profile.subtitleProfiles.map { "\($0.format) \($0.method)" },
                       ["vtt External", "vtt Embed", "srt External", "srt Embed", "vtt Hls"])
    }

    func testSurroundOnlyWhereTheCableTakesIt() {
        let stereo = deviceProfile(JellyfinCapabilities(DeviceFormats(decoders: [avc, aac])))
        XCTAssertFalse(stereo.directPlayProfiles[0].audioCodec.contains("truehd"))
        XCTAssertEqual(stereo.transcodingProfiles[0].audioCodec, "aac")
        let surround = deviceProfile(JellyfinCapabilities(DeviceFormats(
            decoders: [avc, aac], passThrough: ["audio/ac3", "audio/eac3", "audio/vnd.dts.hd", "audio/true-hd"])))
        for codec in ["ac3", "eac3", "dts", "truehd"] { XCTAssertTrue(surround.directPlayProfiles[0].audioCodec.contains(codec)) }
        XCTAssertEqual(surround.transcodingProfiles[0].audioCodec, "eac3,ac3,aac")
    }

    func testPictureSubtitlesStayInTheFileOnlyWhereThePlayerDrawsThem() {
        let android = deviceProfile(JellyfinCapabilities(DeviceFormats(decoders: [avc])))
        for format in ["pgssub", "dvdsub", "dvbsub"] {
            XCTAssertTrue(android.subtitleProfiles.contains { $0.format == format && $0.method == "Embed" })
        }
        XCTAssertTrue(deviceProfile(.appleEngine).subtitleProfiles.contains { $0.format == "pgssub" && $0.method == "Embed" })
    }
}
