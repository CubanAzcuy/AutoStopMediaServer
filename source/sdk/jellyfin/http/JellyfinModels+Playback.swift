// Playing: an item's media sources and streams, what is asked for them, and the playback reports.

struct MediaSourceInfo: Decodable, Sendable {
    var id: String?
    var name: String?
    var container: String?
    var bitrate: Int64?
    var eTag: String?
    var mediaStreams: [MediaStream]?
    var supportsDirectPlay: Bool?
    var supportsDirectStream: Bool?
    var transcodingUrl: String?
    var transcodingSubProtocol: String?
    var transcodingContainer: String?
    var requiredHttpHeaders: [String: String?]?

    enum CodingKeys: String, CodingKey {
        case id = "Id", name = "Name", container = "Container", bitrate = "Bitrate", eTag = "ETag", mediaStreams = "MediaStreams"
        case supportsDirectPlay = "SupportsDirectPlay", supportsDirectStream = "SupportsDirectStream", transcodingUrl = "TranscodingUrl"
        case transcodingSubProtocol = "TranscodingSubProtocol", transcodingContainer = "TranscodingContainer"
        case requiredHttpHeaders = "RequiredHttpHeaders"
    }
}

struct MediaStream: Decodable, Sendable {
    var type: String?
    var index: Int?
    var codec: String?
    var width: Int?
    var height: Int?
    var videoRangeType: String?
    var dvProfile: Int?
    var dvLevel: Int?
    var language: String?
    var title: String?
    var displayTitle: String?
    var channels: Int?
    var channelLayout: String?
    var audioSpatialFormat: String?
    var isDefault: Bool?
    var isForced: Bool?
    var isExternal: Bool?

    enum CodingKeys: String, CodingKey {
        case type = "Type", index = "Index", codec = "Codec", width = "Width", height = "Height", videoRangeType = "VideoRangeType"
        case dvProfile = "DvProfile", dvLevel = "DvLevel", language = "Language", title = "Title", displayTitle = "DisplayTitle"
        case channels = "Channels", channelLayout = "ChannelLayout", audioSpatialFormat = "AudioSpatialFormat", isDefault = "IsDefault"
        case isForced = "IsForced", isExternal = "IsExternal"
    }
}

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
        case userId = "UserId", mediaSourceId = "MediaSourceId", audioStreamIndex = "AudioStreamIndex"
        case subtitleStreamIndex = "SubtitleStreamIndex", deviceProfile = "DeviceProfile", maxStreamingBitrate = "MaxStreamingBitrate"
        case enableDirectPlay = "EnableDirectPlay", enableDirectStream = "EnableDirectStream", enableTranscoding = "EnableTranscoding"
        case allowVideoStreamCopy = "AllowVideoStreamCopy", allowAudioStreamCopy = "AllowAudioStreamCopy"
    }
}

struct PlaybackInfoResponse: Decodable, Sendable {
    var mediaSources: [MediaSourceInfo]?
    var playSessionId: String?

    enum CodingKeys: String, CodingKey {
        case mediaSources = "MediaSources", playSessionId = "PlaySessionId"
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
        case canSeek = "CanSeek", itemId = "ItemId", mediaSourceId = "MediaSourceId", audioStreamIndex = "AudioStreamIndex"
        case subtitleStreamIndex = "SubtitleStreamIndex", isPaused = "IsPaused", isMuted = "IsMuted", positionTicks = "PositionTicks"
        case playMethod = "PlayMethod", playSessionId = "PlaySessionId", repeatMode = "RepeatMode", playbackOrder = "PlaybackOrder"
    }
}

struct PlaybackStopInfo: Encodable, Sendable {
    var itemId: String
    var mediaSourceId: String?
    var positionTicks: Int64
    var playSessionId: String?
    var failed = false

    enum CodingKeys: String, CodingKey {
        case itemId = "ItemId", mediaSourceId = "MediaSourceId", positionTicks = "PositionTicks", playSessionId = "PlaySessionId"
        case failed = "Failed"
    }
}
