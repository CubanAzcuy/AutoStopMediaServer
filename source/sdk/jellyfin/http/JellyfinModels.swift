// What the server sends and is sent: only the fields the app reads, keys as Jellyfin writes them. Every answer's field may be left out. Values
// that are enums in the server's API stay strings, so a new one can't break a whole reply.

struct PublicSystemInfo: Decodable, Sendable {
    var serverName: String?
    var version: String?

    enum CodingKeys: String, CodingKey {
        case serverName = "ServerName", version = "Version"
    }
}

struct AuthenticateUserByName: Encodable, Sendable {
    var username: String
    var password: String

    enum CodingKeys: String, CodingKey {
        case username = "Username", password = "Pw"
    }
}

struct QuickConnectDto: Encodable, Sendable {
    var secret: String

    enum CodingKeys: String, CodingKey {
        case secret = "Secret"
    }
}

struct QuickConnectResult: Decodable, Sendable {
    var authenticated: Bool?
    var code: String?
    var secret: String?

    enum CodingKeys: String, CodingKey {
        case authenticated = "Authenticated", code = "Code", secret = "Secret"
    }
}

struct AuthenticationResult: Decodable, Sendable {
    var user: UserDto?
    var accessToken: String?

    enum CodingKeys: String, CodingKey {
        case user = "User", accessToken = "AccessToken"
    }
}

struct UserDto: Decodable, Sendable {
    var id: String?
    var name: String?
    var hasPassword: Bool?
    var primaryImageTag: String?

    enum CodingKeys: String, CodingKey {
        case id = "Id", name = "Name", hasPassword = "HasPassword", primaryImageTag = "PrimaryImageTag"
    }
}

struct BaseItemQueryResult: Decodable, Sendable {
    var items: [BaseItemDto]?

    enum CodingKeys: String, CodingKey {
        case items = "Items"
    }
}

struct BaseItemDto: Decodable, Sendable {
    var id: String?
    var name: String?
    var type: String?
    var collectionType: String?
    var extraType: String?
    var productionYear: Int?
    var sortName: String?
    var originalTitle: String?
    var overview: String?
    var taglines: [String]?
    var genres: [String]?
    var officialRating: String?
    var communityRating: Float?
    var criticRating: Float?
    var runTimeTicks: Int64?
    var parentIndexNumber: Int?
    var indexNumber: Int?
    var seriesId: String?
    var mediaSources: [MediaSourceInfo]?
    var userData: UserItemDataDto?
    var people: [BaseItemPerson]?
    var chapters: [ChapterInfo]?
    var remoteTrailers: [MediaUrl]?
    var providerIds: [String: String?]?
    var imageTags: [String: String]?
    var imageBlurHashes: [String: [String: String]]?
    var seriesPrimaryImageTag: String?
    var backdropImageTags: [String]?
    var parentBackdropItemId: String?
    var parentBackdropImageTags: [String]?
    var parentThumbItemId: String?
    var parentThumbImageTag: String?
    var parentLogoItemId: String?
    var parentLogoImageTag: String?

    enum CodingKeys: String, CodingKey {
        case id = "Id", name = "Name", type = "Type", collectionType = "CollectionType", extraType = "ExtraType"
        case productionYear = "ProductionYear", sortName = "SortName", originalTitle = "OriginalTitle", overview = "Overview"
        case taglines = "Taglines", genres = "Genres", officialRating = "OfficialRating", communityRating = "CommunityRating"
        case criticRating = "CriticRating", runTimeTicks = "RunTimeTicks", parentIndexNumber = "ParentIndexNumber", indexNumber = "IndexNumber"
        case seriesId = "SeriesId", mediaSources = "MediaSources", userData = "UserData", people = "People", chapters = "Chapters"
        case remoteTrailers = "RemoteTrailers", providerIds = "ProviderIds", imageTags = "ImageTags", imageBlurHashes = "ImageBlurHashes"
        case seriesPrimaryImageTag = "SeriesPrimaryImageTag", backdropImageTags = "BackdropImageTags"
        case parentBackdropItemId = "ParentBackdropItemId", parentBackdropImageTags = "ParentBackdropImageTags"
        case parentThumbItemId = "ParentThumbItemId", parentThumbImageTag = "ParentThumbImageTag"
        case parentLogoItemId = "ParentLogoItemId", parentLogoImageTag = "ParentLogoImageTag"
    }
}

struct UserItemDataDto: Decodable, Sendable {
    var played: Bool?
    var isFavorite: Bool?
    var playbackPositionTicks: Int64?

    enum CodingKeys: String, CodingKey {
        case played = "Played", isFavorite = "IsFavorite", playbackPositionTicks = "PlaybackPositionTicks"
    }
}

struct BaseItemPerson: Decodable, Sendable {
    var id: String?
    var name: String?
    var type: String?
    var role: String?
    var primaryImageTag: String?

    enum CodingKeys: String, CodingKey {
        case id = "Id", name = "Name", type = "Type", role = "Role", primaryImageTag = "PrimaryImageTag"
    }
}

struct ChapterInfo: Decodable, Sendable {
    var startPositionTicks: Int64?
    var name: String?
    var imageTag: String?

    enum CodingKeys: String, CodingKey {
        case startPositionTicks = "StartPositionTicks", name = "Name", imageTag = "ImageTag"
    }
}

struct MediaUrl: Decodable, Sendable {
    var url: String?
    var name: String?

    enum CodingKeys: String, CodingKey {
        case url = "Url", name = "Name"
    }
}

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
    var profile: String?
    var bitDepth: Int?
    var realFrameRate: Double?

    enum CodingKeys: String, CodingKey {
        case profile = "Profile", bitDepth = "BitDepth", realFrameRate = "RealFrameRate"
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

// MARK: - The device profile

struct DeviceProfile: Encodable, Sendable {
    var name: String
    var maxStreamingBitrate: Int
    var maxStaticBitrate: Int
    var directPlayProfiles: [DirectPlayProfile]
    var transcodingProfiles: [TranscodingProfile]
    var codecProfiles: [CodecProfile]
    var subtitleProfiles: [SubtitleProfile]
    var responseProfiles: [ResponseProfile] = []

    enum CodingKeys: String, CodingKey {
        case name = "Name", maxStreamingBitrate = "MaxStreamingBitrate", maxStaticBitrate = "MaxStaticBitrate"
        case directPlayProfiles = "DirectPlayProfiles", transcodingProfiles = "TranscodingProfiles", codecProfiles = "CodecProfiles"
        case subtitleProfiles = "SubtitleProfiles", responseProfiles = "ResponseProfiles"
    }
}

struct DirectPlayProfile: Encodable, Sendable {
    var type: String
    var container: String
    var videoCodec: String
    var audioCodec: String

    enum CodingKeys: String, CodingKey {
        case type = "Type", container = "Container", videoCodec = "VideoCodec", audioCodec = "AudioCodec"
    }
}

struct TranscodingProfile: Encodable, Sendable {
    var type: String
    var context: String
    var streamingProtocol: String
    var container: String
    var videoCodec: String
    var audioCodec: String
    var maxAudioChannels: String
    /// Limits on what has to be encoded anew for the sake of the picture; a picture that is copied is left alone.
    var conditions: [ProfileCondition] = []
    /// When the profile counts at all.
    var applyConditions: [ProfileCondition] = []
    var minSegments: String? = nil
    var breakOnNonKeyFrames: Bool? = nil

    enum CodingKeys: String, CodingKey {
        case applyConditions = "ApplyConditions", minSegments = "MinSegments", breakOnNonKeyFrames = "BreakOnNonKeyFrames"
        case type = "Type", context = "Context", streamingProtocol = "Protocol", container = "Container", videoCodec = "VideoCodec"
        case audioCodec = "AudioCodec", maxAudioChannels = "MaxAudioChannels", conditions = "Conditions"
    }
}

struct CodecProfile: Encodable, Sendable {
    var type: String
    /// Nil: every codec.
    var codec: String?
    var conditions: [ProfileCondition]
    var applyConditions: [ProfileCondition] = []

    enum CodingKeys: String, CodingKey {
        case type = "Type", codec = "Codec", conditions = "Conditions", applyConditions = "ApplyConditions"
    }
}

struct ProfileCondition: Encodable, Equatable, Sendable {
    var condition: String
    var property: String
    var value: String
    var isRequired = false

    enum CodingKeys: String, CodingKey {
        case condition = "Condition", property = "Property", value = "Value", isRequired = "IsRequired"
    }
}

struct ResponseProfile: Encodable, Sendable {
    var type: String
    var container: String
    var mimeType: String

    enum CodingKeys: String, CodingKey {
        case type = "Type", container = "Container", mimeType = "MimeType"
    }
}

struct SubtitleProfile: Encodable, Sendable {
    var format: String
    var method: String

    enum CodingKeys: String, CodingKey {
        case format = "Format", method = "Method"
    }
}
