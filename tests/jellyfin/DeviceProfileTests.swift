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
            reencodeLimit: JellyfinReencodeLimit(width: 1920, height: 1080, bitrate: 12_000_000)))
        XCTAssertEqual(profile.directPlayProfiles.map(\.container), ["none"])
        XCTAssertEqual(profile.transcodingProfiles[0].conditions.map { "\($0.property) \($0.value)" },
                       ["Width 1920", "Height 1080", "VideoBitrate 12000000"])
        XCTAssertEqual(profile.transcodingProfiles[0].videoCodec, "h264")
        XCTAssertEqual(profile.transcodingProfiles[0].audioCodec, "aac")
        XCTAssertEqual(profile.codecProfiles[0].conditions.map(\.property), ["VideoProfile", "VideoLevel", "VideoBitDepth", "VideoRangeType"])
        XCTAssertEqual(profile.codecProfiles[0].conditions.last?.value, "SDR|DOVIWithSDR")
        XCTAssertEqual(profile.subtitleProfiles.map { "\($0.format) \($0.method)" },
                       ["vtt External", "vtt Embed", "srt External", "srt Embed", "vtt Hls"])
    }

    func testABrowserIsCopiedWhatItSaysItPlays() {
        let plain = deviceProfile(.streamsOnly())
        XCTAssertEqual(plain.transcodingProfiles[0].videoCodec, "h264")
        XCTAssertEqual(plain.transcodingProfiles[0].container, "ts")
        XCTAssertEqual(plain.transcodingProfiles[0].audioCodec, "aac,mp3")
        XCTAssertEqual(plain.transcodingProfiles[0].maxAudioChannels, "2")

        let all = deviceProfile(.streamsOnly(videoDepths: ["h264": 10, "hevc": 10, "vp9": 8, "av1": 10],
                                             audio: ["aac", "eac3", "flac"], audioChannels: 6, hdr10: true))
        XCTAssertEqual(all.transcodingProfiles[0].videoCodec, "h264,hevc,vp9,av1")
        XCTAssertEqual(all.transcodingProfiles[0].container, "mp4")
        XCTAssertEqual(all.transcodingProfiles[0].audioCodec, "aac,eac3,flac")
        XCTAssertEqual(all.directPlayProfiles.map(\.container), ["none"])

        let converting = deviceProfile(.streamsOnly(videoDepths: ["h264": 8, "hevc": 10]), converting: true)
        XCTAssertEqual(converting.transcodingProfiles[0].videoCodec, "h264")
        XCTAssertEqual(converting.transcodingProfiles[0].audioCodec, "aac")
        XCTAssertEqual(converting.directPlayProfiles.map(\.videoCodec), ["none"])
        XCTAssertEqual(converting.codecProfiles.count, 0)
    }

    /// Kinds of files and what is expected for a browser that plays H.264, HEVC 10 bit, AAC and nothing else, on an SDR and
    /// an HDR screen: copied into the stream, or encoded anew. The matching here does what Jellyfin does with a profile.
    func testWhatIsCopiedAndWhatIsEncoded() {
        struct File { var video: String; var profile = "high"; var depth = 8; var range = "SDR"; var interlaced = false; var width = 1920 }
        let cases: [(File, sdr: Bool, hdr: Bool)] = [
            (File(video: "h264"), true, true),
            (File(video: "h264", profile: "high 10", depth: 10), false, false),
            (File(video: "h264", interlaced: true), false, false),
            (File(video: "hevc", profile: "main 10", depth: 10, width: 3840), true, true),
            (File(video: "hevc", profile: "main 10", depth: 10, range: "HDR10", width: 3840), false, true),
            (File(video: "hevc", profile: "main 10", depth: 10, range: "DOVIWithHDR10", width: 3840), false, true),
            (File(video: "hevc", profile: "main 10", depth: 10, range: "DOVIWithEL", width: 3840), false, false),
            (File(video: "hevc", profile: "main 10", depth: 10, range: "DOVI", width: 3840), false, false),
            (File(video: "av1", profile: "main"), false, false),
            (File(video: "mpeg2video", profile: "main"), false, false),
            (File(video: "vc1", profile: "advanced"), false, false),
            (File(video: "mpeg4", profile: "advanced simple"), false, false),
        ]
        for (file, sdr, hdr) in cases {
            for (screen, expected) in [(false, sdr), (true, hdr)] {
                let profile = deviceProfile(.streamsOnly(videoDepths: ["h264": 8, "hevc": 10], hdr10: screen))
                let listed = profile.transcodingProfiles[0].videoCodec.split(separator: ",").contains(Substring(file.video))
                let meets = profile.codecProfiles.first { $0.codec == file.video }?.conditions.allSatisfy { condition in
                    switch condition.property {
                    case "Width": file.width <= Int(condition.value)!
                    case "VideoProfile": condition.value.split(separator: "|").contains(Substring(file.profile))
                    case "VideoBitDepth": file.depth <= Int(condition.value)!
                    case "VideoRangeType": condition.value.split(separator: "|").contains(Substring(file.range))
                    case "IsInterlaced": !file.interlaced
                    default: true
                    }
                } ?? false
                XCTAssertEqual(listed && meets, expected, "\(file.video) \(file.profile) \(file.range) on \(screen ? "HDR" : "SDR")")
            }
        }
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
