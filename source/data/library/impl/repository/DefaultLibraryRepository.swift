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
    private static let oversampleTimes = 3

    /// Most favourites read back for a list (each is its own request).
    private static let maxFavorites = 60

    /// Lookups of titles allowed by hand running at once.
    private static let lookupsAtOnce = 4

    let server: any LibraryApi
    private let age: AgeRule
    private let time: TimeRule
    private let watching: any Watching
    private let trakt: TraktStep
    private let clock: DefaultWatchClock
    /// Whether titles keep their links to other apps (YouTube trailers): the owner's only.
    private let outsideLinks: Bool
    private let items: any AccountItemStore
    private let account: AccountKey
    private let catalogSaver: CatalogSaver?

    /// Playback reports go one at a time, in order.
    let reporting = SerialWork()

    /// Marks and picks, saved in order.
    private let saves = SerialWork()

    private let playedIds = Locked<Set<String>>([])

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

    // MARK: - Changes

    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> {
        await saves.run { [watching, trakt] in
            let result = await watching.setPlayed(itemId: itemId, played: played)
            if case .content = result { await trakt.setPlayed(itemId: itemId, played: played) }
            return result
        }
        .value
    }

    func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void> {
        await saves.run { [items, account] () -> ApiResult<Void> in
            do {
                try await items.setFavorite(account: account, itemId: itemId, favorite: favorite)
                return .content(())
            } catch {
                return .error(.unknown(cause: String(describing: error)))
            }
        }
        .value
    }

    func reportPlayback(report: PlaybackReport) {
        if report.event == .started { playedIds.withLock { _ = $0.insert(report.itemId) } }
        clock.played(report)
        reporting.run { [watching, trakt] in
            // A report that fails is left: the next one carries the newer position.
            _ = await watching.report(report)
            await trakt.report(report)
        }
    }

    func choice(itemId: String) async throws -> ItemChoice? {
        try await items.choice(account: account, itemId: itemId)
            .map { stored in
                ItemChoice(
                    versionId: stored.versionId,
                    audioId: stored.audioId,
                    audioLanguage: stored.audioLanguage,
                    subtitleId: stored.subtitleId,
                    subtitleLanguage: stored.subtitleLanguage,
                )
            }
    }

    func saveChoice(itemId: String, choice: ItemChoice) async throws {
        let stored = StoredChoice(
            versionId: choice.versionId,
            audioId: choice.audioId,
            audioLanguage: choice.audioLanguage,
            subtitleId: choice.subtitleId,
            subtitleLanguage: choice.subtitleLanguage,
        )
        try await saves.run { [items, account] () -> Result<Void, any Error> in
            do {
                try await items.saveChoice(account: account, itemId: itemId, choice: stored)
                return .success(())
            } catch {
                return .failure(error)
            }
        }
        .value.get()
    }

    // MARK: - The steps

    /// `titles` as this account sees them: allowed for its age, with its own watching (and
    /// Trakt's), fitting its time.
    private func shown(_ titles: [MediaItem]) async throws -> [MediaItem] {
        try await time.keep(try await seen(titles))
    }

    /// Every step but the time one: what may be opened, whether or not it fits now.
    private func seen(_ titles: [MediaItem]) async throws -> [MediaItem] {
        let adjusted = await trakt.adjust(try await watching.adjust(try await age.keep(titles)))
        if outsideLinks { return adjusted }
        return adjusted.map { title in
            var copy = title
            copy.remoteTrailers = []
            return copy
        }
    }

    private func shownResult(_ result: ApiResult<[MediaItem]>, count: Int = .max) async
        -> ApiResult<[MediaItem]>
    {
        switch result {
            case .error(let error): return .error(error)
            case .content(let titles):
                do { return .content(Array(try await shown(titles).prefix(count))) } catch {
                    return failed(error)
                }
        }
    }

    /// Titles by id (saved on this device), through the same steps; any the server no longer has
    /// are left out. Not a pick.
    private func loadAll(_ ids: [String]) async throws -> [MediaItem] {
        try await shown(await lookUp(ids, atOnce: ids.count))
    }

    /// The titles allowed by hand above the server's ceiling that `matches` and aren't in `listed`
    /// (the server leaves them out of its lists), each asked for by id, which the ceiling doesn't
    /// limit. Nothing is asked when there are none.
    private func allowedByHand(listed: [MediaItem], matches: (CatalogItem) -> Bool) async throws
        -> [MediaItem]
    {
        let allowed = try await age.allowedAboveCeiling().filter(matches)
        if allowed.isEmpty { return [] }
        let listedIds = Set(listed.map(\.id))
        return await lookUp(
            allowed.map(\.itemId).filter { !listedIds.contains($0) },
            atOnce: Self.lookupsAtOnce,
        )
    }

    /// The server's details for `ids`, in their order, no more than `atOnce` asked for at a time.
    private func lookUp(_ ids: [String], atOnce: Int) async -> [MediaItem] {
        await withTaskGroup(of: (Int, MediaItem?).self) { [server] group in
            var found = [MediaItem?](repeating: nil, count: ids.count)
            for (place, id) in ids.enumerated() {
                if place >= atOnce, let done = await group.next() { found[done.0] = done.1 }
                group.addTask { (place, await server.details(itemId: id).contentOrNil) }
            }
            for await done in group { found[done.0] = done.1 }
            return found.compactMap { $0 }
        }
    }

    private func oversample() -> Int { age.limits || time.limits ? Self.oversampleTimes : 1 }

    private var overTheLimit: ApiError {
        .notSupported(what: "this title at this account's age limit")
    }

    private func failed<Value>(_ error: any Error) -> ApiResult<Value> {
        .error(.unknown(cause: String(describing: error)))
    }

    private func favorite(_ title: MediaItem, _ isFavorite: Bool) -> MediaItem {
        var copy = title
        copy.userData.isFavorite = isFavorite
        return copy
    }
}
