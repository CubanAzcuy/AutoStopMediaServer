import DataLibraryApi
import FeatureMainApi
import SdkApi

/// Most titles found (a long-running show has hundreds of episodes).
private let most = 100
/// Only the first shows found give their episodes (each is a request for all of them).
private let showsOpened = 5
/// Shows whose episodes are asked for at once.
private let episodeLoadsAtOnce = 3

/// What the grid's search finds: movies and episodes as they are, a show as its episodes (so OK
/// always plays), each once, and only what can play now (the age limit and, timed, the time left).
public struct SearchPlayableTitles: Sendable {
    private let library: any LibraryRepository
    /// A timed account's time: only what fits is found.
    private let clock: any WatchClock

    public init(library: any LibraryRepository, clock: any WatchClock) {
        self.library = library
        self.clock = clock
    }

    public func callAsFunction(_ query: String) async -> ApiResult<[MediaItem]> {
        switch await library.search(query: query) {
            case .error(let error): return .error(error)
            case .content(let found):
                let opened = Set(found.filter { $0.type == .series }.prefix(showsOpened).map(\.id))
                let wanted = found.filter { $0.type != .series || opened.contains($0.id) }
                var seen = Set<String>()
                let playableOnes = await playable(wanted)
                    .filter { seen.insert($0.id).inserted }
                    .filter { item in item.lengthLeft.map { clock.fits($0) } ?? false }
                return .content(Array(playableOnes.prefix(most)))
        }
    }

    /// Each of `items` itself, or a show's episodes, in the order of `items`, `episodeLoadsAtOnce`
    /// shows at a time.
    private func playable(_ items: [MediaItem]) async -> [MediaItem] {
        var slots = items.map { $0.type == .movie || $0.type == .episode ? [$0] : [] }
        let shows = items.indices.filter { items[$0].type == .series }
        await withTaskGroup(of: (Int, [MediaItem]).self) { group in
            var waiting = shows[...]
            var running = 0
            while running > 0 || !waiting.isEmpty {
                while running < episodeLoadsAtOnce, let index = waiting.popFirst() {
                    let showId = items[index].id
                    group.addTask {
                        if case .content(let episodes) = await library.episodes(seriesId: showId) {
                            (index, episodes)
                        } else {
                            (index, [])
                        }
                    }
                    running += 1
                }
                if let (index, episodes) = await group.next() {
                    slots[index] = episodes
                    running -= 1
                }
            }
        }
        return slots.flatMap { $0 }
    }
}
