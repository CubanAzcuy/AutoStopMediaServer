// Items of a library, as the server sends them.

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
