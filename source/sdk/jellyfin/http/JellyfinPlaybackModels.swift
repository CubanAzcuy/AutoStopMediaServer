// What is sent and received about playback.

struct PlaybackInfoDto: Encodable, Sendable {
    var userId: String?
    var mediaSourceId: String?
    var audioStreamIndex: Int?
    var subtitleStreamIndex: Int?
    var deviceProfile: DeviceProfile
    var maxStreamingBitrate: Int
    var enableDirectPlay: Bool
    var enableDirectStream = true
    var enableTranscoding = true
    var allowVideoStreamCopy = true
    var allowAudioStreamCopy = true

    enum CodingKeys: String, CodingKey {
        case userId = "UserId"
        case mediaSourceId = "MediaSourceId"
        case audioStreamIndex = "AudioStreamIndex"
        case subtitleStreamIndex = "SubtitleStreamIndex"
        case deviceProfile = "DeviceProfile"
        case maxStreamingBitrate = "MaxStreamingBitrate"
        case enableDirectPlay = "EnableDirectPlay"
        case enableDirectStream = "EnableDirectStream"
        case enableTranscoding = "EnableTranscoding"
        case allowVideoStreamCopy = "AllowVideoStreamCopy"
        case allowAudioStreamCopy = "AllowAudioStreamCopy"
    }
}

struct EndpointInfo: Decodable, Sendable {
    var isInNetwork: Bool?

    enum CodingKeys: String, CodingKey {
        case isInNetwork = "IsInNetwork"
    }
}

struct PlaybackInfoResponse: Decodable, Sendable {
    var mediaSources: [MediaSourceInfo]?
    var playSessionId: String?

    enum CodingKeys: String, CodingKey {
        case mediaSources = "MediaSources"
        case playSessionId = "PlaySessionId"
    }
}

/// A playback start or progress report.
struct PlaybackStateInfo: Encodable, Sendable {
    var canSeek = true
    var itemId: String
    var mediaSourceId: String?
    var audioStreamIndex: Int?
    var subtitleStreamIndex: Int
    var isPaused: Bool
    var isMuted = false
    var positionTicks: Int64
    var playMethod: String
    var playSessionId: String?
    var repeatMode = "RepeatNone"
    var playbackOrder = "Default"

    enum CodingKeys: String, CodingKey {
        case canSeek = "CanSeek"
        case itemId = "ItemId"
        case mediaSourceId = "MediaSourceId"
        case audioStreamIndex = "AudioStreamIndex"
        case subtitleStreamIndex = "SubtitleStreamIndex"
        case isPaused = "IsPaused"
        case isMuted = "IsMuted"
        case positionTicks = "PositionTicks"
        case playMethod = "PlayMethod"
        case playSessionId = "PlaySessionId"
        case repeatMode = "RepeatMode"
        case playbackOrder = "PlaybackOrder"
    }
}

struct PlaybackStopInfo: Encodable, Sendable {
    var itemId: String
    var mediaSourceId: String?
    var positionTicks: Int64
    var playSessionId: String?
    var failed = false

    enum CodingKeys: String, CodingKey {
        case itemId = "ItemId"
        case mediaSourceId = "MediaSourceId"
        case positionTicks = "PositionTicks"
        case playSessionId = "PlaySessionId"
        case failed = "Failed"
    }
}
