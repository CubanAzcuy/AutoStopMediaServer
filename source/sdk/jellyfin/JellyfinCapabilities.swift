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
    /// False: no Dolby Vision file is copied into the stream, not even for its base layer.
    public var playsDolbyVisionFiles: Bool
    /// True: what has to be encoded anew is made H.264, which costs the server less; HEVC is still copied.
    public var encodesH264First: Bool

    public static let allTextSubtitleFormats = ["srt", "subrip", "vtt", "webvtt", "ass", "ssa"]

    /// What ExoPlayer and FFmpeg read as a file.
    public static let allContainers = ["mkv", "webm", "mp4", "m4v", "mov", "ts", "mpegts", "m2ts"]

    public init(videoDecoders: [JellyfinVideoDecoder], audioCodecs: [String], passthroughCodecs: [String] = [],
                hdrTypes: Set<JellyfinHdrType> = [], dolbyVisionDecoder: Bool = false, containers: [String] = JellyfinCapabilities.allContainers,
                drawsPictureSubtitles: Bool = true, takesHevcStreams: Bool = true,
                textSubtitleFormats: [String] = JellyfinCapabilities.allTextSubtitleFormats, hlsContainer: String = "ts",
                playsDolbyVisionFiles: Bool = true, encodesH264First: Bool = false) {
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
        self.playsDolbyVisionFiles = playsDolbyVisionFiles
        self.encodesH264First = encodesH264First
    }

    /// For a platform that hasn't said: H.264 up to 4K and the common sound formats, on an SDR screen.
    public static let basic = JellyfinCapabilities(
        videoDecoders: [JellyfinVideoDecoder(codec: "h264", maxWidth: 4096, maxHeight: 2304,
                                             profiles: ["baseline", "main", "high"], maxLevel: 52)],
        audioCodecs: ["aac", "mp3", "ac3", "eac3", "flac", "opus"])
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
