import SdkApi

/// What the server says about one audio or subtitle track inside the file: what tells it apart in
/// the player's own list, where ids are the player's and a track the box can't play is left out.
public struct FileTrack: Hashable, Sendable {
    public var language: String?
    public var title: String?
    public var isForced: Bool
    /// Subtitles drawn as pictures that some players don't list at all (PGS, DVD, DVB).
    public var isPicture: Bool
    /// As the server names it ("eac3", "pgssub").
    public var codec: String?
    /// Sound only.
    public var channels: Int?
    /// The server's number for it: Jellyfin's is the stream's place in the file.
    public var index: Int?
    public var isExternal: Bool

    public init(
        language: String? = nil,
        title: String? = nil,
        isForced: Bool = false,
        isPicture: Bool = false,
        codec: String? = nil,
        channels: Int? = nil,
        index: Int? = nil,
        isExternal: Bool = false,
    ) {
        self.language = language
        self.title = title
        self.isForced = isForced
        self.isPicture = isPicture
        self.codec = codec
        self.channels = channels
        self.index = index
        self.isExternal = isExternal
    }

    init(_ track: AudioTrack) {
        self.init(
            language: track.language,
            title: track.title,
            codec: track.codec,
            channels: track.channels,
            index: Int(track.id),
        )
    }

    init(_ track: SubtitleTrack) {
        self.init(
            language: track.language,
            title: track.title,
            isForced: track.isForced,
            isPicture: track.isPicture,
            codec: track.codec,
            index: Int(track.id),
            isExternal: track.isExternal,
        )
    }
}

extension SubtitleTrack {
    /// Drawn as pictures (PGS, DVD, DVB), not text.
    var isPicture: Bool { ["pgs", "vobsub", "dvbsub"].contains(codecKey(codec) ?? "") }
}
