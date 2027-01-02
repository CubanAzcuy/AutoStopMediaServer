// What the server sends and is sent: only the fields the app reads, keys as Jellyfin writes them.
// Every answer's field may be left out. Values that are enums in the server's API stay strings, so
// a new one can't break a whole reply.

struct PublicSystemInfo: Decodable, Sendable {
    var serverName: String?
    var version: String?

    enum CodingKeys: String, CodingKey {
        case serverName = "ServerName"
        case version = "Version"
    }
}

struct AuthenticateUserByName: Encodable, Sendable {
    var username: String
    var password: String

    enum CodingKeys: String, CodingKey {
        case username = "Username"
        case password = "Pw"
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
        case authenticated = "Authenticated"
        case code = "Code"
        case secret = "Secret"
    }
}

struct AuthenticationResult: Decodable, Sendable {
    var user: UserDto?
    var accessToken: String?

    enum CodingKeys: String, CodingKey {
        case user = "User"
        case accessToken = "AccessToken"
    }
}

struct UserDto: Decodable, Sendable {
    var id: String?
    var name: String?
    var hasPassword: Bool?
    var primaryImageTag: String?

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case hasPassword = "HasPassword"
        case primaryImageTag = "PrimaryImageTag"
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
        case id = "Id"
        case name = "Name"
        case type = "Type"
        case collectionType = "CollectionType"
        case extraType = "ExtraType"
        case productionYear = "ProductionYear"
        case sortName = "SortName"
        case originalTitle = "OriginalTitle"
        case overview = "Overview"
        case taglines = "Taglines"
        case genres = "Genres"
        case officialRating = "OfficialRating"
        case communityRating = "CommunityRating"
        case criticRating = "CriticRating"
        case runTimeTicks = "RunTimeTicks"
        case parentIndexNumber = "ParentIndexNumber"
        case indexNumber = "IndexNumber"
        case seriesId = "SeriesId"
        case mediaSources = "MediaSources"
        case userData = "UserData"
        case people = "People"
        case chapters = "Chapters"
        case remoteTrailers = "RemoteTrailers"
        case providerIds = "ProviderIds"
        case imageTags = "ImageTags"
        case imageBlurHashes = "ImageBlurHashes"
        case seriesPrimaryImageTag = "SeriesPrimaryImageTag"
        case backdropImageTags = "BackdropImageTags"
        case parentBackdropItemId = "ParentBackdropItemId"
        case parentBackdropImageTags = "ParentBackdropImageTags"
        case parentThumbItemId = "ParentThumbItemId"
        case parentThumbImageTag = "ParentThumbImageTag"
        case parentLogoItemId = "ParentLogoItemId"
        case parentLogoImageTag = "ParentLogoImageTag"
    }
}

struct UserItemDataDto: Decodable, Sendable {
    var played: Bool?
    var isFavorite: Bool?
    var playbackPositionTicks: Int64?

    enum CodingKeys: String, CodingKey {
        case played = "Played"
        case isFavorite = "IsFavorite"
        case playbackPositionTicks = "PlaybackPositionTicks"
    }
}

struct BaseItemPerson: Decodable, Sendable {
    var id: String?
    var name: String?
    var type: String?
    var role: String?
    var primaryImageTag: String?

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case type = "Type"
        case role = "Role"
        case primaryImageTag = "PrimaryImageTag"
    }
}

struct ChapterInfo: Decodable, Sendable {
    var startPositionTicks: Int64?
    var name: String?
    var imageTag: String?

    enum CodingKeys: String, CodingKey {
        case startPositionTicks = "StartPositionTicks"
        case name = "Name"
        case imageTag = "ImageTag"
    }
}

struct MediaUrl: Decodable, Sendable {
    var url: String?
    var name: String?

    enum CodingKeys: String, CodingKey {
        case url = "Url"
        case name = "Name"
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
        case id = "Id"
        case name = "Name"
        case container = "Container"
        case bitrate = "Bitrate"
        case eTag = "ETag"
        case mediaStreams = "MediaStreams"
        case supportsDirectPlay = "SupportsDirectPlay"
        case supportsDirectStream = "SupportsDirectStream"
        case transcodingUrl = "TranscodingUrl"
        case transcodingSubProtocol = "TranscodingSubProtocol"
        case transcodingContainer = "TranscodingContainer"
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
        case profile = "Profile"
        case bitDepth = "BitDepth"
        case realFrameRate = "RealFrameRate"
        case type = "Type"
        case index = "Index"
        case codec = "Codec"
        case width = "Width"
        case height = "Height"
        case videoRangeType = "VideoRangeType"
        case dvProfile = "DvProfile"
        case dvLevel = "DvLevel"
        case language = "Language"
        case title = "Title"
        case displayTitle = "DisplayTitle"
        case channels = "Channels"
        case channelLayout = "ChannelLayout"
        case audioSpatialFormat = "AudioSpatialFormat"
        case isDefault = "IsDefault"
        case isForced = "IsForced"
        case isExternal = "IsExternal"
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
