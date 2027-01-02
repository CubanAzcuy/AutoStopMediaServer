/// A movie, show or episode. Lists (home shelves, library pages, search) fill everything except
/// `versions`, which is heavy (every file and its tracks); `LibraryApi.details` fills that too, for
/// the details screen and playback.
public struct MediaItem: Hashable, Sendable {
    public var id: String
    /// The title, in the server's display language.
    public var name: String
    public var year: Int?
    public var type: ItemType
    public var libraryId: String?
    /// The title A–Z lists sort by, without a leading "The / A / An" ("Batman" for "The Batman"):
    /// its first letter is the item's letter in an A–Z index. The server's sort title when it has
    /// one.
    public var sortName: String
    /// An episode's season (0 = specials). Nil for anything else.
    public var seasonNumber: Int?
    /// An episode's number in its season. Nil for anything else.
    public var episodeNumber: Int?
    /// An episode's show (its id). Nil for anything else.
    public var seriesId: String?
    /// The title in its original language, when it differs (e.g. "千と千尋の神隠し").
    public var originalTitle: String?
    /// The synopsis.
    public var overview: String?
    /// The one-line hook ("In space no one can hear you scream.").
    public var tagline: String?
    public var genres: [String]
    /// The age rating as the server has it: an MPA rating ("PG-13", "R") or a TV one ("TV-MA").
    public var officialRating: String?
    public var ratings: Ratings
    /// Its pictures (poster, backdrop, …): see `Artwork`.
    public var artwork: Artwork
    /// Every file / edition, with its video, audio and subtitle tracks.
    public var versions: [MediaVersion]
    /// How long it runs.
    public var runtime: Duration?
    /// Watched, favourite, and where the user stopped.
    public var userData: UserData
    /// Cast and crew, in the server's order (main cast first). Only from `details`.
    public var people: [Person]
    /// Chapters, in order. Only from `details`.
    public var chapters: [Chapter]
    /// Trailers hosted elsewhere (YouTube links). Only from `details`; on-server trailers are
    /// extras.
    public var remoteTrailers: [RemoteTrailer]
    /// Its TMDB / IMDb / TVDB ids, for other services (Trakt).
    public var externalIds: ExternalIds

    public init(
        id: String,
        name: String,
        year: Int?,
        type: ItemType,
        libraryId: String?,
        sortName: String? = nil,
        seasonNumber: Int? = nil,
        episodeNumber: Int? = nil,
        seriesId: String? = nil,
        originalTitle: String? = nil,
        overview: String? = nil,
        tagline: String? = nil,
        genres: [String] = [],
        officialRating: String? = nil,
        ratings: Ratings = .none,
        artwork: Artwork = .none,
        versions: [MediaVersion] = [],
        runtime: Duration? = nil,
        userData: UserData = .none,
        people: [Person] = [],
        chapters: [Chapter] = [],
        remoteTrailers: [RemoteTrailer] = [],
        externalIds: ExternalIds = .none,
    ) {
        self.id = id
        self.name = name
        self.year = year
        self.type = type
        self.libraryId = libraryId
        self.sortName = sortName ?? name
        self.seasonNumber = seasonNumber
        self.episodeNumber = episodeNumber
        self.seriesId = seriesId
        self.originalTitle = originalTitle
        self.overview = overview
        self.tagline = tagline
        self.genres = genres
        self.officialRating = officialRating
        self.ratings = ratings
        self.artwork = artwork
        self.versions = versions
        self.runtime = runtime
        self.userData = userData
        self.people = people
        self.chapters = chapters
        self.remoteTrailers = remoteTrailers
        self.externalIds = externalIds
    }

    /// The best video across its versions: the highest resolution, HDR before SDR at the same one.
    /// Nil when there are no versions (a series, or a list result without them).
    public var bestVideo: VideoTrack? {
        versions.compactMap(\.video)
            .min { first, second in
                (first.resolution.rank, first.isHdr ? 0 : 1) < (
                    second.resolution.rank, second.isHdr ? 0 : 1,
                )
            }
    }
}

/// What the item is. `video`: any other video, a trailer, featurette or clip (an extra): it plays,
/// but has no page and isn't in lists. Music, folders and collections are left out of results.
public enum ItemType: Hashable, Sendable { case movie, series, episode, video }

/// Scores from the server's metadata, nil when it has none. `community`: the audience score, 0–10
/// (Jellyfin's community rating, Plex's audience rating). `critic`: the critics' score, 0–100
/// (Rotten Tomatoes style).
public struct Ratings: Hashable, Sendable {
    public var community: Float?
    public var critic: Int?

    public init(community: Float? = nil, critic: Int? = nil) {
        self.community = community
        self.critic = critic
    }

    public static let none = Ratings()
}
