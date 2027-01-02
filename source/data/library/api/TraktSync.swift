import CoreStorageApi

// In Kotlin these are in integrations/trakt/api. They are here until that module is ported, because
// the repository calls them.

/// A title's ids, as Trakt matches them: any one is enough.
public struct TraktIds: Hashable, Sendable {
    public var tmdb: Int?
    public var imdb: String?
    public var tvdb: Int?

    public init(tmdb: Int? = nil, imdb: String? = nil, tvdb: Int? = nil) {
        self.tmdb = tmdb
        self.imdb = imdb
        self.tvdb = tvdb
    }

    public var isEmpty: Bool { tmdb == nil && imdb == nil && tvdb == nil }

    /// Lookup keys, one per id it has ("tmdb:603").
    public var keys: [String] {
        [tmdb.map { "tmdb:\($0)" }, imdb.map { "imdb:\($0)" }, tvdb.map { "tvdb:\($0)" }]
            .compactMap { $0 }
    }
}

/// Something to track: a movie, or one episode of a show (by the show's ids and its numbers).
public enum TraktMedia: Hashable, Sendable {
    case movie(TraktIds)
    case episode(show: TraktIds, season: Int, number: Int)
}

public enum ScrobbleAction: String, Sendable { case start, pause, stop }

/// What a Trakt user has watched, for looking titles up by any of their ids.
public struct TraktWatched: Equatable, Sendable {
    private var movieKeys: Set<String>
    private var episodeKeys: Set<String>

    /// `episodes`: each a `TraktMedia.episode`.
    public init(movies: [TraktIds], episodes: [TraktMedia]) {
        movieKeys = Set(movies.flatMap(\.keys))
        episodeKeys = Set(episodes.flatMap(TraktWatched.keysOf))
    }

    public static let nothing = TraktWatched(movies: [], episodes: [])

    public var isEmpty: Bool { movieKeys.isEmpty && episodeKeys.isEmpty }

    public func has(_ media: TraktMedia) -> Bool {
        switch media {
            case .movie(let ids): ids.keys.contains { movieKeys.contains($0) }
            case .episode: TraktWatched.keysOf(media).contains { episodeKeys.contains($0) }
        }
    }

    /// A copy with `media` marked watched (or not), without asking Trakt again.
    public func with(_ media: TraktMedia, watched: Bool) -> TraktWatched {
        var copy = self
        switch media {
            case .movie(let ids):
                if watched {
                    copy.movieKeys.formUnion(ids.keys)
                } else {
                    copy.movieKeys.subtract(ids.keys)
                }
            case .episode:
                let keys = TraktWatched.keysOf(media)
                if watched {
                    copy.episodeKeys.formUnion(keys)
                } else {
                    copy.episodeKeys.subtract(keys)
                }
        }
        return copy
    }

    /// An episode's keys: one per show id, with its numbers ("tmdb:1399/1/3"). None for a movie.
    private static func keysOf(_ media: TraktMedia) -> [String] {
        guard case .episode(let show, let season, let number) = media else { return [] }
        return show.keys.map { "\($0)/\(season)/\(number)" }
    }
}

/// What the library sends to Trakt and reads back, for one account. An account that isn't linked
/// does nothing; Trakt being unreachable is logged, never thrown (watching goes on without it).
public protocol TraktSync: Sendable {
    /// Whether `account` is linked (nothing else here does anything if not).
    func isLinked(account: AccountKey) async -> Bool

    /// Playing `media` started, paused or stopped at `progressPercent` (0–100).
    func scrobble(
        account: AccountKey,
        action: ScrobbleAction,
        media: TraktMedia,
        progressPercent: Double,
    ) async

    /// Marked watched (or not) by hand.
    func setWatched(account: AccountKey, media: TraktMedia, watched: Bool) async

    /// What `account` has watched on Trakt (asked again every few minutes); nothing when not
    /// linked.
    func watched(account: AccountKey) async -> TraktWatched
}
