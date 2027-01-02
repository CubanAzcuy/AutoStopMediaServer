/// One file / edition of an item (e.g. "4K Dolby Vision" and "1080p"), with its tracks. The ids are
/// what playback asks the server for: `id` picks the version, a track's id picks that track.
public struct MediaVersion: Hashable, Sendable {
    /// Picks this version for playback (Jellyfin: media source id; Plex: media id).
    public var id: String
    /// The server's name for it, or one made from the video ("4K Dolby Vision P8").
    public var name: String
    /// The file format ("mkv", "mp4").
    public var container: String?
    public var bitrateBps: Int64?
    /// The main video track; nil for a file the server couldn't read.
    public var video: VideoTrack?
    public var audio: [AudioTrack]
    public var subtitles: [SubtitleTrack]

    public init(
        id: String,
        name: String,
        container: String? = nil,
        bitrateBps: Int64? = nil,
        video: VideoTrack? = nil,
        audio: [AudioTrack] = [],
        subtitles: [SubtitleTrack] = [],
    ) {
        self.id = id
        self.name = name
        self.container = container
        self.bitrateBps = bitrateBps
        self.video = video
        self.audio = audio
        self.subtitles = subtitles
    }
}

public struct VideoTrack: Hashable, Sendable {
    /// Picks this track for playback (Jellyfin: stream index; Plex: stream id).
    public var id: String
    public var codec: String?
    public var width: Int?
    public var height: Int?
    public var resolution: Resolution
    public var range: DynamicRange
    /// Set when `range` is Dolby Vision: its profile and what it falls back to.
    public var dolbyVision: DolbyVision?
    /// The codec's profile ("Main 10"), bits a colour, and pictures a second, where the server
    /// says.
    public var profile: String?
    public var bitDepth: Int?
    public var frameRate: Double?

    /// `resolution`: worked out from the size when not given.
    public init(
        id: String,
        codec: String? = nil,
        width: Int? = nil,
        height: Int? = nil,
        resolution: Resolution? = nil,
        range: DynamicRange = .sdr,
        dolbyVision: DolbyVision? = nil,
        profile: String? = nil,
        bitDepth: Int? = nil,
        frameRate: Double? = nil,
    ) {
        self.id = id
        self.codec = codec
        self.width = width
        self.height = height
        self.resolution = resolution ?? Resolution.from(width: width, height: height)
        self.range = range
        self.dolbyVision = dolbyVision
        self.profile = profile
        self.bitDepth = bitDepth
        self.frameRate = frameRate
    }

    /// Any HDR (HDR10, HDR10+, HLG or Dolby Vision).
    public var isHdr: Bool { range != .sdr }

    /// A plain name for it, for a version the server didn't name: "4K Dolby Vision P8", "1080p
    /// HDR10".
    public func describe() -> String {
        let size =
            switch resolution {
                case .uhd4K: "4K"
                case .fhd1080p: "1080p"
                case .hd720p: "720p"
                case .sd: "SD"
                case .unknown: "Video"
            }
        let light =
            switch range {
                case .sdr: ""
                case .hdr10: " HDR10"
                case .hdr10Plus: " HDR10+"
                case .hlg: " HLG"
                case .dolbyVision: " Dolby Vision" + (dolbyVision?.profile.map { " P\($0)" } ?? "")
            }
        return size + light
    }
}

/// The video's size class, from its width and height (a 3840×1600 scope film is still 4K).
public enum Resolution: Hashable, Sendable, CaseIterable {
    case uhd4K, fhd1080p, hd720p, sd, unknown

    /// Its place from the best down.
    var rank: Int { Resolution.allCases.firstIndex(of: self) ?? Resolution.allCases.count }

    public static func from(width: Int?, height: Int?) -> Resolution {
        if width == nil, height == nil { return .unknown }
        let wide = width ?? 0
        let tall = height ?? 0
        if wide >= 3200 || tall >= 2000 { return .uhd4K }
        if wide >= 1700 || tall >= 1000 { return .fhd1080p }
        if wide >= 1200 || tall >= 700 { return .hd720p }
        return .sd
    }
}

/// The video's dynamic range. Dolby Vision details (profile, fallback) are in `DolbyVision`.
public enum DynamicRange: Hashable, Sendable { case sdr, hdr10, hdr10Plus, hlg, dolbyVision }

/// Which Dolby Vision. `profile` (5, 7, 8…) decides what the TV can play: 5 has no fallback, 7 has
/// an enhancement layer, 8 carries an HDR10 / HLG / SDR base. `fallback` is that base, shown on a
/// screen without Dolby Vision; nil when there's none (profile 5) or the server doesn't say.
public struct DolbyVision: Hashable, Sendable {
    public var profile: Int?
    public var level: Int?
    public var fallback: DynamicRange?
    /// Has a profile 7 enhancement layer (most TVs and players ignore it).
    public var hasEnhancementLayer: Bool

    public init(
        profile: Int? = nil,
        level: Int? = nil,
        fallback: DynamicRange? = nil,
        hasEnhancementLayer: Bool = false,
    ) {
        self.profile = profile
        self.level = level
        self.fallback = fallback
        self.hasEnhancementLayer = hasEnhancementLayer
    }
}

public struct AudioTrack: Hashable, Sendable {
    /// Picks this track for playback (Jellyfin: stream index; Plex: stream id).
    public var id: String
    /// ISO 639 code ("eng", "jpn").
    public var language: String?
    /// The track's own name, or the server's description ("English - Dolby TrueHD 7.1 - Default").
    public var title: String?
    public var codec: String?
    public var channels: Int?
    /// "5.1", "7.1", "stereo"…
    public var layout: String?
    /// Atmos / DTS:X on top of the codec, if any.
    public var spatial: SpatialAudio?
    public var isDefault: Bool

    public init(
        id: String,
        language: String? = nil,
        title: String? = nil,
        codec: String? = nil,
        channels: Int? = nil,
        layout: String? = nil,
        spatial: SpatialAudio? = nil,
        isDefault: Bool = false,
    ) {
        self.id = id
        self.language = language
        self.title = title
        self.codec = codec
        self.channels = channels
        self.layout = layout
        self.spatial = spatial
        self.isDefault = isDefault
    }
}

public enum SpatialAudio: Hashable, Sendable { case dolbyAtmos, dtsX }

public struct SubtitleTrack: Hashable, Sendable {
    /// Picks this track for playback (Jellyfin: stream index; Plex: stream id).
    public var id: String
    public var language: String?
    public var title: String?
    /// "srt", "ass", "pgssub"… (image formats like PGS need burning in on some players).
    public var codec: String?
    public var isDefault: Bool
    /// Only the foreign-language parts ("forced" subtitles).
    public var isForced: Bool
    /// A separate file next to the video, not inside it.
    public var isExternal: Bool
    /// Where to fetch a subtitle kept in a separate file (absolute, with no token in it); nil for
    /// one inside the video file.
    public var url: String?
    /// Where a PGS track is fetched from as a file of pictures (absolute, with no token in it), one
    /// inside the video too; nil where the server gives none.
    public var picturesUrl: String?

    public init(
        id: String,
        language: String? = nil,
        title: String? = nil,
        codec: String? = nil,
        isDefault: Bool = false,
        isForced: Bool = false,
        isExternal: Bool = false,
        url: String? = nil,
        picturesUrl: String? = nil,
    ) {
        self.id = id
        self.language = language
        self.title = title
        self.codec = codec
        self.isDefault = isDefault
        self.isForced = isForced
        self.isExternal = isExternal
        self.url = url
        self.picturesUrl = picturesUrl
    }

    /// The `codec`s that are text: a separate file of one of these can be fetched and drawn by the
    /// player.
    public static let textCodecs: Set<String> = ["srt", "subrip", "vtt", "webvtt", "ass", "ssa"]
}
