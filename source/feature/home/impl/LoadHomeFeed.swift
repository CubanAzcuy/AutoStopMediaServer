import DataLibraryApi
import FeatureMainApi
import SdkApi
import SdkSession

/// What Home shows, by look: the usual rows, or the grid look's grid.
enum HomeFeed: Equatable, Sendable {
    /// The spotlight's titles and the shelves, in the server's order.
    case rows(spotlight: [MediaItem], shelves: Shelves)
    /// One grid of titles (see `HomeGrid`).
    case grid([MediaItem])

    /// Nothing at all to show.
    var isEmpty: Bool {
        switch self {
            case .rows(let spotlight, let shelves):
                spotlight.isEmpty && shelves.allSatisfy { $0.items.isEmpty }
            case .grid(let items): items.isEmpty
        }
    }

    /// The title with this id, wherever on the page it is.
    func item(_ itemId: String) -> MediaItem? {
        switch self {
            case .rows(let spotlight, let shelves):
                (spotlight + shelves.flatMap(\.items)).first { $0.id == itemId }
            case .grid(let items): items.first { $0.id == itemId }
        }
    }
}

/// Random movies to fall back on for the spotlight (a few, in case some are already in it).
private let randomMovieCount = 5
/// An age-limited sub account's Home: the spotlight's newest and random picks, and its rows' size.
private let kidsNewest = 2
private let kidsRandom = 3
private let kidsRow = 12
/// Asked for, to have `kidsRow` left once the age limit has taken out what's too old.
private let kidsAsk = 40
/// Random movies and episodes asked for, for the grid to pick from.
private let gridAsk = 40

/// Loads Home for the signed-in account's look, asking for everything it needs at once.
struct LoadHomeFeed: Sendable {
    let active: AccountSession
    let library: any LibraryRepository
    /// A timed account: the grid only has what fits in the time left.
    let clock: any WatchClock

    /// Home now. `shown`: what's on screen already (the grid keeps what still fits of it). A
    /// request that failed is a failure, not an empty library (see `unlessFailed`).
    func callAsFunction(shown: HomeFeed?) async -> ApiResult<HomeFeed> {
        if active.isGrid { return await grid(shown: shown) }
        if active.isSimpleApp { return await simple(shown: shown) }
        return await standard()
    }

    /// The grid look's Home (see `HomeGrid`): its favourites, what it's watched more than once, and
    /// random movies and episodes, all already within its age limit and the time left. Shown again:
    /// the titles played since, and any that no longer fit, are swapped for new ones; the rest
    /// stay.
    private func grid(shown: HomeFeed?) async -> ApiResult<HomeFeed> {
        let played = library.playedThisSignIn
        var shownItems: [MediaItem]?
        if case .grid(let items) = shown { shownItems = items }
        let keep = (shownItems ?? []).filter { !played.contains($0.id) && clock.fitsNow($0) }
        if let shown, let shownItems, keep.count == shownItems.count { return .content(shown) }
        async let favoritesAsked = library.favorites()
        async let rewatchedAsked = try? library.rewatched(limit: HomeGrid.size)
        async let moviesAsked = library.randomItems(type: .movies, count: gridAsk)
        async let episodesAsked = library.randomEpisodes(count: gridAsk)
        let favorites = await favoritesAsked
        let rewatched = await rewatchedAsked ?? []
        let randomMovies = await moviesAsked
        let randomEpisodes = await episodesAsked
        var random = SystemRandomNumberGenerator()
        let picked = HomeGrid.pick(
            favorites: favorites.contentOrNil ?? [],
            rewatched: rewatched,
            randomMovies: randomMovies.contentOrNil ?? [],
            randomEpisodes: randomEpisodes.contentOrNil ?? [],
            fits: { clock.fitsNow($0) },
            keep: keep,
            exclude: played,
            random: &random,
        )
        return unlessFailed(
            .grid(picked),
            shown: shown,
            failures: [favorites.errorOrNil, randomMovies.errorOrNil, randomEpisodes.errorOrNil],
        )
    }

    /// A sub account's Home (its library only has titles up to its age): the spotlight is the
    /// `kidsNewest` newest and `kidsRandom` random titles; then the last thing watched only, up to
    /// `kidsRow` random episodes, and up to `kidsRow` random movies. No Latest row.
    private func simple(shown: HomeFeed?) async -> ApiResult<HomeFeed> {
        async let moviesAsked = library.randomItems(type: .movies, count: kidsAsk)
        async let showsAsked = library.randomItems(type: .shows, count: kidsAsk)
        async let episodesAsked = library.randomEpisodes(count: kidsAsk)
        switch await library.fetchHome() {
            case .error(let error): return .error(error)
            case .content(let home):
                let movies = await moviesAsked
                let shows = await showsAsked
                let episodes = await episodesAsked
                let randomMovies = movies.contentOrNil ?? []
                let newest = Array((home[.latest] ?? []).prefix(kidsNewest))
                let picked = (randomMovies + (shows.contentOrNil ?? [])).shuffled()
                    .filter { item in !newest.contains { $0.id == item.id } }.prefix(kidsRandom)
                let shelves = shelvesOf(
                    (.continueWatching, Array((home[.continueWatching] ?? []).prefix(1))),
                    (.tv, Array((episodes.contentOrNil ?? []).prefix(kidsRow))),
                    (.movies, Array(randomMovies.shuffled().prefix(kidsRow))),
                )
                return unlessFailed(
                    .rows(spotlight: newest + picked, shelves: shelves),
                    shown: shown,
                    failures: [movies.errorOrNil, shows.errorOrNil, episodes.errorOrNil],
                )
        }
    }

    /// The home shelves, with the user's favourites and a few random movies for the spotlight, all
    /// at once (see `spotlightsOf`). Only the shelves are needed: without the others the spotlight
    /// just has fewer cards.
    private func standard() async -> ApiResult<HomeFeed> {
        async let favoritesAsked = library.favorites()
        async let moviesAsked = library.randomItems(type: .movies, count: randomMovieCount)
        switch await library.fetchHome() {
            case .error(let error): return .error(error)
            case .content(let home):
                let randomMovies = await moviesAsked
                var random = SystemRandomNumberGenerator()
                let spotlight = spotlightsOf(
                    shelves: home,
                    favorites: await favoritesAsked.contentOrNil ?? [],
                    randomMovies: randomMovies.contentOrNil ?? [],
                    random: &random,
                )
                return unlessFailed(
                    .rows(spotlight: spotlight, shelves: home),
                    shown: nil,
                    failures: [randomMovies.errorOrNil],
                )
        }
    }

    /// `feed`, unless a request failed and it would show too little: nothing at all, or less than
    /// what's `shown` already. Then the failure, so nobody takes it for an empty library.
    private func unlessFailed(_ feed: HomeFeed, shown: HomeFeed?, failures: [ApiError?])
        -> ApiResult<HomeFeed>
    {
        if let failure = failures.compactMap({ $0 }).first, shown != nil || feed.isEmpty {
            return .error(failure)
        }
        return .content(feed)
    }
}

extension WatchClock {
    /// What's left of `item` fits in the time left (unknown length: only when there's no time
    /// limit).
    func fitsNow(_ item: MediaItem) -> Bool {
        item.lengthLeft.map { fits($0) } ?? (session == .unlimited)
    }
}
