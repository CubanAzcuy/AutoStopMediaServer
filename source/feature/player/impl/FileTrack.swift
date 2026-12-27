import SdkApi

/// What the server says about one audio or subtitle track inside the file: what tells it apart in the player's own list, where ids are the
/// player's and a track the box can't play is left out.
public struct FileTrack: Hashable, Sendable {
    public var language: String?
    public var title: String?
    public var isForced: Bool
    /// Subtitles drawn as pictures that some players don't list at all (PGS, DVB).
    public var isPicture: Bool

    public init(language: String? = nil, title: String? = nil, isForced: Bool = false, isPicture: Bool = false) {
        self.language = language
        self.title = title
        self.isForced = isForced
        self.isPicture = isPicture
    }

    init(_ track: AudioTrack) {
        self.init(language: track.language, title: track.title)
    }

    init(_ track: SubtitleTrack) {
        let codec = track.codec?.lowercased() ?? ""
        self.init(language: track.language, title: track.title, isForced: track.isForced,
                  isPicture: codec.contains("pgs") || codec.contains("dvbsub") || codec.contains("dvb_sub"))
    }
}
