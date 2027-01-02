import SdkApi

/// The poster grid's `size` titles. Only movies and episodes that can play now (`fits`: in the time
/// left, for a timed account) and whose length is known.
/// - Where from: `favoriteShare` of them favourites; of the rest, `rewatchedShare` watched more
///   than once; the rest at random. A source that runs short leaves its places to random.
/// - What: about half movies, half TV; movies stop at half, TV fills whatever's left.
/// - Each pick is the longest that fits (the most out of the time), from its source.
/// - Not enough of anything: whatever fits fills the rest.
/// Coming back from playing: the titles in `keep` stay, and only the gaps (what was watched, what
/// no longer fits) get new ones; nothing in `exclude` comes back. The result is one list, shortest
/// first.
enum HomeGrid {
    static let size = 25
    private static let favoriteShare = 0.25
    private static let rewatchedShare = 0.30

    static func pick(
        favorites: [MediaItem],
        rewatched: [MediaItem],
        randomMovies: [MediaItem],
        randomEpisodes: [MediaItem],
        fits: @escaping (MediaItem) -> Bool,
        keep: [MediaItem] = [],
        exclude: Set<String> = [],
        random: inout some RandomNumberGenerator,
    ) -> [MediaItem] {
        var picking = GridPicking(keep: Array(keep.prefix(size)), exclude: exclude, fits: fits)
        let favoriteCount = Int((Double(size) * favoriteShare).rounded())
        let rewatchedCount = Int((Double(size - favoriteCount) * rewatchedShare).rounded())
        let favoriteIds = Set(favorites.map(\.id))
        let rewatchedIds = Set(rewatched.map(\.id))
        let randomPool = (randomMovies + randomEpisodes).shuffled(using: &random)
        // What's kept counts towards its source's share.
        picking.take(
            from: favorites,
            count: favoriteCount - picking.ids.intersection(favoriteIds).count,
        )
        picking.take(
            from: rewatched,
            count: rewatchedCount
                - picking.ids.intersection(rewatchedIds).subtracting(favoriteIds).count,
        )
        picking.take(from: randomPool, count: size - picking.picked.count)
        // Short: anything that fits, movies past half too.
        picking.take(
            from: randomPool + favorites + rewatched,
            count: size - picking.picked.count,
            capMovies: false,
        )
        return picking.picked.sorted { ($0.runtime ?? .zero) < ($1.runtime ?? .zero) }
    }
}

/// The grid as it fills.
private struct GridPicking {
    private(set) var picked: [MediaItem] = []
    private(set) var ids = Set<String>()
    private let exclude: Set<String>
    private let fits: (MediaItem) -> Bool
    private let movieCap = HomeGrid.size / 2

    init(keep: [MediaItem], exclude: Set<String>, fits: @escaping (MediaItem) -> Bool) {
        self.exclude = exclude
        self.fits = fits
        for item in keep { add(item) }
    }

    /// Up to `count` from `pool`: the kind that's behind first, the longest of it.
    mutating func take(from pool: [MediaItem], count: Int, capMovies: Bool = true) {
        for _ in 0..<max(count, 0) {
            if picked.count >= HomeGrid.size { return }
            let movies = picked.filter { $0.type == .movie }.count
            let moviesAllowed = !capMovies || movies < movieCap
            let wantMovie = moviesAllowed && movies <= picked.count - movies
            let candidates = pool.filter { usable($0) }
            let next =
                longest(candidates.filter { ($0.type == .movie) == wantMovie })
                ?? longest(candidates.filter { $0.type == .episode || moviesAllowed })
            guard let next else { return }
            add(next)
        }
    }

    private func usable(_ item: MediaItem) -> Bool {
        !ids.contains(item.id) && !exclude.contains(item.id) && item.runtime != nil
            && (item.type == .movie || item.type == .episode) && fits(item)
    }

    private func longest(_ items: [MediaItem]) -> MediaItem? {
        items.max { ($0.runtime ?? .zero) < ($1.runtime ?? .zero) }
    }

    private mutating func add(_ item: MediaItem) {
        if ids.insert(item.id).inserted { picked.append(item) }
    }
}
