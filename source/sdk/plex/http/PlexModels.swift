struct IdentityContainer: Decodable, Equatable, Sendable {
    var version: String?
    var machineIdentifier: String?
}

struct SectionsContainer: Decodable, Equatable, Sendable {
    @PlexDefault var directory: [PlexDirectory] = []

    enum CodingKeys: String, CodingKey {
        case directory = "Directory"
    }
}

struct PlexDirectory: Decodable, Equatable, Sendable {
    @PlexDefault var key: String = ""
    @PlexDefault var title: String = ""
    @PlexDefault var type: String = ""
}

struct MetadataContainer: Decodable, Equatable, Sendable {
    @PlexDefault var metadata: [PlexMetadata] = []
    /// How many there are in all, when only a page of them was asked for.
    var totalSize: Int?

    enum CodingKeys: String, CodingKey {
        case totalSize
        case metadata = "Metadata"
    }
}

struct HubContainer: Decodable, Equatable, Sendable {
    @PlexDefault var hub: [PlexHub] = []

    enum CodingKeys: String, CodingKey {
        case hub = "Hub"
    }
}

struct PlexHub: Decodable, Equatable, Sendable {
    @PlexDefault var metadata: [PlexMetadata] = []

    enum CodingKeys: String, CodingKey {
        case metadata = "Metadata"
    }
}

struct PlexMetadata: Decodable, Equatable, Sendable {
    /// Its id; a row without one is skipped.
    @PlexDefault var ratingKey: String = ""
    @PlexDefault var title: String = ""
    /// Four colours from the artwork's corners (newer servers), as "rrggbb".
    var ultraBlurColors: PlexUltraBlurColors?
    /// The title to sort by ("Matrix, The" style handled by Plex; missing: sort by `title`).
    var titleSort: String?
    var year: Int?
    var type: String?
    /// An episode's number in its season.
    var index: Int?
    /// An episode's season number (0 = specials).
    var parentIndex: Int?
    /// The poster (an episode's still, for an episode). Paths like "/library/metadata/1/thumb/…".
    var thumb: String?
    /// The wide background picture (Plex's backdrop).
    var art: String?
    var banner: String?
    /// An episode's show (its ratingKey).
    var grandparentRatingKey: String?
    /// An episode's show: its poster and background.
    var grandparentThumb: String?
    var grandparentArt: String?
    /// The newer typed list: "coverPoster", "background", "snapshot", "clearLogo".
    @PlexDefault var images: [PlexImage] = []
    /// The synopsis.
    var summary: String?
    var originalTitle: String?
    var tagline: String?
    /// The age rating ("PG-13", "TV-MA").
    var contentRating: String?
    /// Critics' score, 0–10 (e.g. Rotten Tomatoes / 10).
    var rating: Float?
    /// Audience score, 0–10.
    var audienceRating: Float?
    @PlexDefault var genres: [PlexTag] = []
    @PlexDefault var media: [PlexMedia] = []
    /// Length in milliseconds.
    var duration: Int64?
    /// Where the user stopped, in milliseconds; absent if not started.
    var viewOffset: Int64?
    /// Times watched; 0 or absent = unwatched.
    var viewCount: Int?
    @PlexDefault var roles: [PlexPerson] = []
    @PlexDefault var directors: [PlexPerson] = []
    @PlexDefault var writers: [PlexPerson] = []
    @PlexDefault var producers: [PlexPerson] = []
    /// Only with includeChapters=1 (the single-item call).
    @PlexDefault var chapters: [PlexChapter] = []
    /// Its ids elsewhere ("tmdb://603", "imdb://tt0133093"); only with includeGuids=1.
    @PlexDefault var guids: [PlexGuid] = []
    /// Set on an extra: 1 trailer, 2 deleted scene, 3 interview, 5 behind the scenes, 6 scene,
    /// 10 featurette, 11 short.
    var extraType: Int?

    enum CodingKeys: String, CodingKey {
        case ratingKey, title, titleSort, year, type, index, parentIndex, thumb, art, banner,
            grandparentRatingKey, grandparentThumb, grandparentArt, summary, originalTitle, tagline,
            contentRating, rating, audienceRating, duration, viewOffset, viewCount, extraType
        case ultraBlurColors = "UltraBlurColors"
        case images = "Image"
        case genres = "Genre"
        case media = "Media"
        case roles = "Role"
        case directors = "Director"
        case writers = "Writer"
        case producers = "Producer"
        case chapters = "Chapter"
        case guids = "Guid"
    }
}

/// Cast or crew: `tag` is the name, `role` the character (actors only).
struct PlexPerson: Decodable, Equatable, Sendable {
    var id: Int64?
    @PlexDefault var tag: String = ""
    var role: String?
    var thumb: String?
}

/// A chapter: times in milliseconds.
struct PlexChapter: Decodable, Equatable, Sendable {
    var tag: String?
    @PlexDefault var startTimeOffset: Int64 = 0
    var thumb: String?
}

struct PlexImage: Decodable, Equatable, Sendable {
    @PlexDefault var type: String = ""
    @PlexDefault var url: String = ""
}

/// A named tag on an item (a genre, label, …).
struct PlexTag: Decodable, Equatable, Sendable {
    @PlexDefault var tag: String = ""
}

struct PlexMedia: Decodable, Equatable, Sendable {
    @PlexDefault var id: Int64 = 0
    var videoResolution: String?
    var bitrate: Int64?
    var container: String?
    var width: Int?
    var height: Int?
    @PlexDefault var part: [PlexPart] = []

    enum CodingKeys: String, CodingKey {
        case id, videoResolution, bitrate, container, width, height
        case part = "Part"
    }
}

/// One file of a `PlexMedia`. `key`: its path on the server, to stream it as it is
/// ("/library/parts/…/file.mkv").
struct PlexPart: Decodable, Equatable, Sendable {
    var key: String?
    @PlexDefault var stream: [PlexStream] = []

    enum CodingKeys: String, CodingKey {
        case key
        case stream = "Stream"
    }
}

/// streamType: 1 = video, 2 = audio, 3 = subtitle. `id` picks the track for playback. Dolby Vision:
/// `doviPresent` with its profile / level, and `doviBlCompatId` says the base layer (1 / 6 = HDR10,
/// 2 = SDR, 4 = HLG, 0 = none). `colorTrc`: "smpte2084" = PQ (HDR10), "arib-std-b67" = HLG.
struct PlexStream: Decodable, Equatable, Sendable {
    @PlexDefault var id: Int64 = 0
    @PlexDefault var streamType: Int = 0
    var codec: String?
    var displayTitle: String?
    var extendedDisplayTitle: String?
    var title: String?
    /// The language's name ("English"); `languageCode` is the ISO 639-2 code ("eng").
    var language: String?
    var languageCode: String?
    var width: Int?
    var height: Int?
    var channels: Int?
    var audioChannelLayout: String?
    @PlexBoolean var `default`: Bool = false
    @PlexBoolean var forced: Bool = false
    /// Set on a subtitle that's a separate file (its download path).
    var key: String?
    var colorTrc: String?
    @PlexBoolean var doviPresent: Bool = false
    var doviProfile: Int?
    var doviLevel: Int?
    var doviBlCompatId: Int?
    @PlexBoolean var doviElPresent: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, streamType, codec, displayTitle, extendedDisplayTitle, title, language,
            languageCode, width, height, channels, audioChannelLayout, `default`, forced, key,
            colorTrc
        case doviPresent = "DOVIPresent"
        case doviProfile = "DOVIProfile"
        case doviLevel = "DOVILevel"
        case doviBlCompatId = "DOVIBLCompatID"
        case doviElPresent = "DOVIELPresent"
    }
}

struct PlexPin: Decodable, Equatable, Sendable {
    var id: Int64
    @PlexDefault var code: String = ""
    var authToken: String?
}

/// The plex.tv account a token belongs to.
struct PlexAccount: Decodable, Equatable, Sendable {
    var id: Int64
    var username: String?
    var title: String?
    /// Avatar: a full https URL on plex.tv, no token needed.
    var thumb: String?
}

/// Something on the plex.tv account (a server, a player, …). Servers have "server" in `provides`.
/// `accessToken` is the token for this server: the account's own for owned servers, a separate one
/// for servers shared with the account.
struct PlexResource: Decodable, Equatable, Sendable {
    @PlexDefault var name: String = ""
    @PlexDefault var clientIdentifier: String = ""
    var provides: String?
    @PlexBoolean var owned: Bool = false
    var accessToken: String?
    var productVersion: String?
    var connections: [PlexConnection]?

    var isServer: Bool { (provides ?? "").split(separator: ",").contains("server") }
}

/// One way to reach a resource. `uri` is the address to use (often an https `*.plex.direct` name);
/// `address` and `port` are the raw IP and port. `local` = same network; `relay` = through Plex's
/// relay (slow, capped).
struct PlexConnection: Decodable, Equatable, Sendable {
    var `protocol`: String = "http"
    var address: String = ""
    var port: Int = 32400
    var uri: String = ""
    @PlexBoolean var local: Bool = false
    @PlexBoolean var relay: Bool = false

    enum CodingKeys: String, CodingKey {
        case `protocol`, address, port, uri, local, relay
    }
}

/// The server's root container: its display name.
struct PlexServerRoot: Decodable, Equatable, Sendable {
    var friendlyName: String?
    var version: String?
}

/// The artwork's colour at each corner, "rrggbb" (Plex's UltraBlur, for backgrounds).
struct PlexUltraBlurColors: Decodable, Equatable, Sendable {
    var topLeft: String?
    var topRight: String?
    var bottomLeft: String?
    var bottomRight: String?
}

/// One of an item's outside ids, e.g. "tmdb://603".
struct PlexGuid: Decodable, Equatable, Sendable {
    @PlexDefault var id: String = ""
}

extension PlexConnection {
    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        `protocol` = try fields.decodeIfPresent(String.self, forKey: .protocol) ?? "http"
        address = try fields.decodeIfPresent(String.self, forKey: .address) ?? ""
        port = try fields.decodeIfPresent(Int.self, forKey: .port) ?? 32400
        uri = try fields.decodeIfPresent(String.self, forKey: .uri) ?? ""
        _local = try fields.decode(PlexBoolean.self, forKey: .local)
        _relay = try fields.decode(PlexBoolean.self, forKey: .relay)
    }

    init(
        address: String = "",
        port: Int = 32400,
        uri: String = "",
        local: Bool = false,
        relay: Bool = false,
    ) {
        self.address = address
        self.port = port
        self.uri = uri
        self.local = local
        self.relay = relay
    }
}
