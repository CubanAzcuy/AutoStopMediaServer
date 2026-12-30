/// What this box can play, told to the client from outside: each platform reads it from its own decoders, screen and sound output (in Kotlin,
/// `JellyfinDeviceProfile.kt` read Android's). It is asked for on every playback, because where the sound goes changes what can pass through.
public struct JellyfinCapabilities: Equatable, Sendable {
    /// Per video codec, the most capable decoder. HEVC, AV1 and VP9 only with a hardware one: in software they stutter on a TV box.
    public var videoDecoders: [JellyfinVideoDecoder]
    /// The audio codecs decoded here (Jellyfin's names: "aac", "eac3", "dts"…).
    public var audioCodecs: [String]
    /// The surround formats the HDMI output takes as they are. None while the sound goes elsewhere (headphones): a DTS track would play silent.
    public var passthroughCodecs: [String]
    /// The HDR kinds the screen shows now: none on an SDR one.
    public var hdrTypes: Set<JellyfinHdrType>
    public var dolbyVisionDecoder: Bool
    /// The containers the player reads.
    public var containers: [String]
    /// False: the player shows no picture subtitles, so the server puts them in the video.
    public var drawsPictureSubtitles: Bool
    /// False: the player takes no HEVC in the server's HLS stream (Apple's AVPlayer wants it in fragmented MP4, ours is MPEG-TS).
    public var takesHevcStreams: Bool
    /// The text subtitles the player reads from a file. The server converts the others to one of them.
    public var textSubtitleFormats: [String]
    /// The segments of the server's HLS stream: "ts", or "mp4" (fragmented), which HEVC needs in a browser.
    public var hlsContainer: String
    /// True: what has to be encoded anew is made H.264, which costs the server less; HEVC is still copied.
    public var encodesH264First: Bool
    /// The most a picture that has to be encoded anew is made; nil: as large as it was. Copying is not limited by it.
    public var reencodeLimit: JellyfinReencodeLimit?
    /// The most sound channels asked of a stream the server makes.
    public var maxAudioChannels: Int
    /// False: an interlaced picture is encoded anew, which makes it progressive.
    public var playsInterlaced: Bool

    public static let allTextSubtitleFormats = ["srt", "subrip", "vtt", "webvtt", "ass", "ssa"]

    /// What ExoPlayer and FFmpeg read as a file.
    public static let allContainers = ["mkv", "webm", "mp4", "m4v", "mov", "ts", "mpegts", "m2ts"]

    public init(videoDecoders: [JellyfinVideoDecoder], audioCodecs: [String], passthroughCodecs: [String] = [],
                hdrTypes: Set<JellyfinHdrType> = [], dolbyVisionDecoder: Bool = false, containers: [String] = JellyfinCapabilities.allContainers,
                drawsPictureSubtitles: Bool = true, takesHevcStreams: Bool = true,
                textSubtitleFormats: [String] = JellyfinCapabilities.allTextSubtitleFormats, hlsContainer: String = "ts",
                encodesH264First: Bool = false, reencodeLimit: JellyfinReencodeLimit? = nil,
                maxAudioChannels: Int = 6, playsInterlaced: Bool = true) {
        self.videoDecoders = videoDecoders
        self.audioCodecs = audioCodecs
        self.passthroughCodecs = passthroughCodecs
        self.hdrTypes = hdrTypes
        self.dolbyVisionDecoder = dolbyVisionDecoder
        self.containers = containers
        self.drawsPictureSubtitles = drawsPictureSubtitles
        self.takesHevcStreams = takesHevcStreams
        self.textSubtitleFormats = textSubtitleFormats
        self.hlsContainer = hlsContainer
        self.encodesH264First = encodesH264First
        self.reencodeLimit = reencodeLimit
        self.maxAudioChannels = maxAudioChannels
        self.playsInterlaced = playsInterlaced
    }

    /// For a player that is only ever given the server's HLS stream (a web page), from what it says it plays: a picture of one
    /// of the `videoDepths` codecs ("h264", "hevc", "vp9", "av1", with the most bits a sample) and sound of the `audio` codecs
    /// are copied into the stream. Anything else is encoded anew, to H.264 no larger than 1080p and to AAC. Dolby Vision is
    /// never asked for: a file with an HDR10, HLG or plain picture under it gives that.
    public static func streamsOnly(videoDepths: [String: Int] = ["h264": 8], audio: [String] = ["aac", "mp3"], audioChannels: Int = 2,
                                   hdr10: Bool = false, hlg: Bool = false) -> JellyfinCapabilities {
        let decoders = ["h264", "hevc", "vp9", "av1"].compactMap { codec -> JellyfinVideoDecoder? in
            guard let depth = videoDepths[codec] else { return nil }
            let tenBit = depth >= 10
            let (profiles, level): ([String], Int?) = switch codec {
            case "h264": (["baseline", "main", "high"] + (tenBit ? ["high 10"] : []), 52)
            case "hevc": (tenBit ? ["main", "main 10"] : ["main"], 153)
            case "vp9": (tenBit ? ["profile 0", "profile 2"] : ["profile 0"], nil)
            default: (["main"], nil)
            }
            return JellyfinVideoDecoder(codec: codec, maxWidth: 4096, maxHeight: 2304, profiles: profiles, maxLevel: level,
                                        maxBitDepth: depth)
        }
        // H.264 and the older sound formats go in MPEG-TS; the others need fragmented MP4.
        let fragmented = decoders.contains { $0.codec != "h264" } || audio.contains { $0 == "flac" || $0 == "opus" }
        var hdr: Set<JellyfinHdrType> = []
        if hdr10 { hdr.formUnion([.hdr10, .hdr10Plus]) }
        if hlg { hdr.insert(.hlg) }
        return JellyfinCapabilities(
            videoDecoders: decoders, audioCodecs: audio, hdrTypes: hdr, containers: [], drawsPictureSubtitles: false,
            takesHevcStreams: videoDepths["hevc"] != nil, textSubtitleFormats: ["vtt", "webvtt", "srt", "subrip"],
            hlsContainer: fragmented ? "mp4" : "ts", encodesH264First: true,
            reencodeLimit: JellyfinReencodeLimit(width: 1920, height: 1080, bitrate: 12_000_000),
            maxAudioChannels: audioChannels, playsInterlaced: false)
    }

    /// For a platform that hasn't said: H.264 up to 4K and the common sound formats, on an SDR screen.
    public static let basic = JellyfinCapabilities(
        videoDecoders: [JellyfinVideoDecoder(codec: "h264", maxWidth: 4096, maxHeight: 2304,
                                             profiles: ["baseline", "main", "high"], maxLevel: 52)],
        audioCodecs: ["aac", "mp3", "ac3", "eac3", "flac", "opus"])
}

public struct JellyfinReencodeLimit: Hashable, Sendable {
    public var width: Int
    public var height: Int
    /// Bits a second, of the picture.
    public var bitrate: Int

    public init(width: Int, height: Int, bitrate: Int) {
        self.width = width
        self.height = height
        self.bitrate = bitrate
    }
}

/// One video decoder's limits. `codec`, `profiles` and `maxLevel` as Jellyfin names them: "hevc", "main 10", and H.264 "4.1" as 41, HEVC level
/// × 30 (5.1 is 153). No bitrate limit (decoders report it unreliably).
public struct JellyfinVideoDecoder: Equatable, Sendable {
    public var codec: String
    public var maxWidth: Int?
    public var maxHeight: Int?
    public var profiles: [String]
    public var maxLevel: Int?
    /// 8 or 10; nil: whatever the profiles allow.
    public var maxBitDepth: Int?

    public init(codec: String, maxWidth: Int? = nil, maxHeight: Int? = nil, profiles: [String] = [], maxLevel: Int? = nil,
                maxBitDepth: Int? = nil) {
        self.codec = codec
        self.maxWidth = maxWidth
        self.maxHeight = maxHeight
        self.profiles = profiles
        self.maxLevel = maxLevel
        self.maxBitDepth = maxBitDepth
    }
}

public enum JellyfinHdrType: Hashable, Sendable { case hdr10, hlg, hdr10Plus, dolbyVision }
