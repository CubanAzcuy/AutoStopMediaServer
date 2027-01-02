import CoreBasics
import CoreStorageApi
import DataLibraryApi
import SdkApi

/// `LibraryRepository`: asks the `server` once, then runs what comes back through the same steps
/// for every account:
/// 1. `age`: drop what's over the age limit;
/// 2. `watching`: this account's resume points and watched marks;
/// 3. `trakt`: watched on Trakt shows as watched (a linked account; playing and marking go there
///    too);
/// 4. `time`: drop what doesn't fit in the time left (after 2: what's left of a title counts).
/// A sub account's titles also lose their links out of the app (no `outsideLinks`). Favourites,
/// picks and rewatches are this account's, on this device (`items`, as `account`). The owner's full
/// lists are saved for Common Sense (`catalogSaver`; nil for a sub account).
final class DefaultLibraryRepository: LibraryRepository {
    /// Random picks ask for this many times as many while a rule drops titles.
    static let oversampleTimes = 3

    /// Most favourites read back for a list (each is its own request).
    private static let maxFavorites = 60

    /// Lookups of titles allowed by hand running at once.
    static let lookupsAtOnce = 4

    let server: any LibraryApi
    let age: AgeRule
    let time: TimeRule
    let watching: any Watching
    let trakt: TraktStep
    let clock: DefaultWatchClock
    /// Whether titles keep their links to other apps (YouTube trailers): the owner's only.
    let outsideLinks: Bool
    let items: any AccountItemStore
    let account: AccountKey
    private let catalogSaver: CatalogSaver?

    /// Playback reports go one at a time, in order.
    let reporting = SerialWork()

    /// Marks and picks, saved in order.
    let saves = SerialWork()

    let playedIds = Locked<Set<String>>([])

    init(
        server: any LibraryApi,
        age: AgeRule,
        time: TimeRule,
        watching: any Watching,
        trakt: TraktStep,
        clock: DefaultWatchClock,
        outsideLinks: Bool,
        items: any AccountItemStore,
        account: AccountKey,
        catalogSaver: CatalogSaver?,
    ) {
        self.server = server
        self.age = age
        self.time = time
        self.watching = watching
        self.trakt = trakt
        self.clock = clock
        self.outsideLinks = outsideLinks
        self.items = items
        self.account = account
        self.catalogSaver = catalogSaver
    }

    var playedThisSignIn: Set<String> { playedIds.withLock { $0 } }

    // MARK: - Lists

    func fetchHome() async -> ApiResult<Shelves> {
        switch await server.fetchHome() {
            case .error(let error): return .error(error)
            case .content(let home):
                do {
                    let own = try await watching.continueWatching()
                    var shelves: [Shelf] = []
                    if let own {
                        shelves.append(
                            Shelf(key: .continueWatching, items: try await loadAll(own))
                        )
                    }
                    for shelf in home where own == nil || shelf.key != .continueWatching {
                        shelves.append(Shelf(key: shelf.key, items: try await shown(shelf.items)))
                    }
                    return .content(Shelves(shelves))
                } catch {
                    return failed(error)
                }
        }
    }

    func fetchAll(type: LibraryType) async -> ApiResult<[MediaItem]> {
        switch await server.fetchAll(type: type) {
            case .error(let error): return .error(error)
            case .content(let all):
                // A list that couldn't be saved is still shown: it's saved again at the next load.
                try? await catalogSaver?.save(type: type, titles: all)
                do {
                    let byHand = try await allowedByHand(listed: all) { saved in
                        saved.kind == type.catalogKind
                    }
                    return .content(try await shown(all.withInTitleOrder(byHand)))
                } catch {
                    return failed(error)
                }
        }
    }

    func favorites() async -> ApiResult<[MediaItem]> {
        do {
            let ids = try await items.favorites(account: account)
            let titles = try await loadAll(Array(ids.prefix(Self.maxFavorites)))
            return .content(titles.map { favorite($0, true) })
        } catch {
            return failed(error)
        }
    }

    func randomItems(type: LibraryType, count: Int) async -> ApiResult<[MediaItem]> {
        await shownResult(
            await server.randomItems(type: type, count: count * oversample()),
            count: count,
        )
    }

    func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]> {
        await shownResult(await server.randomEpisodes(count: count * oversample()), count: count)
    }

    func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]> {
        await shownResult(await server.similar(itemId: itemId, limit: limit))
    }

    func episodes(seriesId: String) async -> ApiResult<[MediaItem]> {
        await shownResult(await server.episodes(seriesId: seriesId))
    }

    func search(query: String) async -> ApiResult<[MediaItem]> {
        switch await server.search(query: query) {
            case .error(let error): return .error(error)
            case .content(let found):
                let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
                do {
                    let byHand = try await allowedByHand(listed: found) { saved in
                        !words.isEmpty
                            && saved.title.range(of: words, options: .caseInsensitive) != nil
                    }
                    return .content(try await shown(found + byHand))
                } catch {
                    return failed(error)
                }
        }
    }

    func rewatched(limit: Int) async throws -> [MediaItem] {
        try await loadAll(try await items.rewatched(account: account, limit: limit))
    }

    // MARK: - One title

    /// Opening a title counts as picking something (the idle clock starts again). Not time-limited:
    /// what's open can be seen.
    func details(itemId: String) async -> ApiResult<MediaItem> {
        clock.picked()
        switch await server.details(itemId: itemId) {
            case .error(let error): return .error(error)
            case .content(let found):
                do {
                    guard let allowed = try await seen([found]).first else {
                        return .error(overTheLimit)
                    }
                    return .content(
                        favorite(
                            allowed,
                            try await items.favorites(account: account).contains(itemId),
                        )
                    )
                } catch {
                    return failed(error)
                }
        }
    }

    func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?> {
        switch await server.nextEpisode(episodeId: episodeId) {
            case .error(let error): return .error(error)
            case .content(let next):
                do { return .content(try await shown([next].compactMap { $0 }).first) } catch {
                    return failed(error)
                }
        }
    }

    /// Age and watching, but no time rule: the player checks the time when the user asks for it.
    func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?> {
        switch await server.previousEpisode(episodeId: episodeId) {
            case .error(let error): return .error(error)
            case .content(let previous):
                do { return .content(try await seen([previous].compactMap { $0 }).first) } catch {
                    return failed(error)
                }
        }
    }

    /// Bonus videos aren't rated, so an age-limited account gets none.
    func extras(itemId: String) async -> ApiResult<[Extra]> {
        if age.limits { return .content([]) }
        return await server.extras(itemId: itemId)
    }

    /// Unlike the Kotlin app, an age-limited account's title is checked first: an id alone must not
    /// be enough to play it.
    func possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?)
        async -> ApiResult<[PlaybackStream]>
    {
        if age.limits {
            switch await server.details(itemId: itemId) {
                case .error(let error): return .error(error)
                case .content(let found):
                    do {
                        if try await age.keep([found]).isEmpty { return .error(overTheLimit) }
                    } catch {
                        return failed(error)
                    }
            }
        }
        return await server.possibleStreams(
            itemId: itemId,
            versionId: versionId,
            audioId: audioId,
            subtitleId: subtitleId,
        )
    }
}
