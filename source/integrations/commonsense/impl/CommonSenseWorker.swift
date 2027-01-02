import CoreAiApi
import CoreStorageApi
import IntegrationsCommonSenseApi
import SwiftMultiplatformHttp

/// A start or check that fails (no network, Apify down) is tried this many times.
private let maxAttempts = 5
/// The backup asks about at most this many titles per sync (a question each).
private let maxBackupTitles = 80

/// Why a sync or a page read stopped, in words for the screen.
public struct CommonSenseSyncError: Error, Equatable, CustomStringConvertible {
    public var description: String
}

/// How a sync ended: `rated` newly rated of `total` looked up.
public struct SyncResult: Equatable, Sendable {
    public var rated: Int
    public var total: Int
}

/// What a step of a sync leads to.
private enum SyncStep {
    case next(SavedSync)
    case done(SyncResult)
}

/// What a check says about its run.
private enum Settling {
    case checkAgain(LookupRun)
    case settled
    case endedEarly
}

/// The Common Sense sync: one pass, cancellable, carried on from what the store holds when it was
/// cut off. The lookups run on Apify. In phases:
///
/// 1. **Titles:** one search for every title never looked up; a check every `checkEvery` saves the
///    reviews found so far (they show at once).
/// 2. **Pages** (the backup): for the titles the search missed, candidate review pages (the
///    language model's suggestions and guesses from the title, see `CandidatePages`) are gathered
///    (each saved as it's found), then read in one run; a page is kept when its year and kind fit
///    the title. What's still missing then is marked not found (never asked about again; it can be
///    linked by hand).
/// 3. **Page** (by hand, `readPage`): one page the user chose for one title, taken as it is.
///
/// A lookup that has finished gets one more check `checkEvery` later before anything is marked (the
/// results list lags the run's status). One that ends early marks nothing: the next sync retries.
public struct CommonSenseWorker: Sendable {
    private let catalog: any CatalogStore
    private let commonSense: any CommonSenseApi
    private let model: any LanguageModel
    private let runs: StartedRuns
    private let checkEvery: Duration
    /// The wait before the second try of a failed step; it doubles each time.
    private let retryAfter: Duration

    public init(
        catalog: any CatalogStore,
        commonSense: any CommonSenseApi,
        model: any LanguageModel,
        runStore: any CommonSenseRunStore,
        checkEvery: Duration = .seconds(60),
        retryAfter: Duration = .seconds(60),
    ) {
        self.catalog = catalog
        self.commonSense = commonSense
        self.model = model
        runs = StartedRuns(store: runStore)
        self.checkEvery = checkEvery
        self.retryAfter = retryAfter
    }

    /// One sync at a time per user on a server.
    static func uniqueName(_ owner: LibraryOwner) -> String {
        "common-sense-sync:\(owner.baseUrl):\(owner.userId)"
    }

    /// One page by hand at a time per title.
    static func pageWorkName(_ owner: LibraryOwner, itemId: String) -> String {
        "common-sense-page:\(owner.baseUrl):\(itemId)"
    }

    /// Whether a sync was cut off and `sync` would carry it on.
    public func hasUnfinishedSync(owner: LibraryOwner) async -> Bool {
        await runs.read(Self.uniqueName(owner), as: SavedSync.self) != nil
    }

    /// Looks up `owner`'s titles never looked up (the library must be saved), or carries on the
    /// sync that was cut off. `progress` gets the titles rated so far of the total. Throws
    /// `CancellationError`, keeping its place, or why it stopped.
    public func sync(
        owner: LibraryOwner,
        progress: @Sendable (_ rated: Int, _ total: Int) -> Void = { _, _ in },
    ) async throws -> SyncResult {
        let work = Self.uniqueName(owner)
        var saved = await runs.read(work, as: SavedSync.self)
        while true {
            if let saved { progress(saved.rated, saved.total) }
            let step = try await attempting(forgetting: work) { [saved] in
                try await take(saved, owner: owner)
            }
            switch step {
                case .next(let next):
                    saved = next
                    await runs.save(next, work: work)
                case .done(let result):
                    await runs.forget(work)
                    return result
            }
        }
    }

    /// Reads the page at `pageUrl` and links it to `itemId`, whatever its year.
    public func readPage(owner: LibraryOwner, itemId: String, pageUrl: String) async throws {
        let work = Self.pageWorkName(owner, itemId: itemId)
        var page: SavedPage
        if let saved = await runs.read(work, as: SavedPage.self), saved.address == pageUrl {
            page = saved
        } else {
            let lookup = try await attempting(forgetting: work) {
                try await commonSense.startPages(pages: [pageUrl])
            }
            page = SavedPage(address: pageUrl, run: LookupRun(lookup: lookup, asked: 1))
            await runs.save(page, work: work)
        }
        while true {
            try await Task.sleep(for: checkEvery)
            let lookup = page.run.lookup
            let progress = try await attempting(forgetting: work) {
                try await commonSense.check(lookup: lookup)
            }
            if let review = progress.matches.first?.review {
                try await attempting(forgetting: work) {
                    try await catalog.saveCommonSense(
                        baseUrl: owner.baseUrl,
                        found: [itemId: review],
                        notFound: [],
                    )
                }
                if progress.state == .running { try? await commonSense.stop(lookup: lookup) }
                await runs.forget(work)
                return
            }
            if progress.state != .running && page.run.sawFinished {
                await runs.forget(work)
                throw CommonSenseSyncError(
                    description: "that address isn't a Common Sense review page"
                )
            }
            page.run.sawFinished = progress.state != .running
            await runs.save(page, work: work)
        }
    }

    /// Runs `step` up to `maxAttempts` times, waiting longer each time. When it gives up, `work`'s
    /// record goes, unless the network was the trouble: the run is paid for, and the next `resume`
    /// or `start` carries on with it (the Kotlin app's work waits for a network).
    private func attempting<Value: Sendable>(
        forgetting work: String,
        _ step: @Sendable () async throws -> Value,
    ) async throws -> Value {
        var attempt = 1
        var pause = retryAfter
        while true {
            do {
                return try await step()
            } catch {
                // A cancelled request can fail as a network error.
                try Task.checkCancellation()
                // Trying again can't help without a token, or after a lookup that ended.
                if attempt >= maxAttempts || error is NoApifyToken || error is CommonSenseSyncError
                {
                    if !(error is HttpError) { await runs.forget(work) }
                    throw CommonSenseSyncError(description: String(describing: error))
                }
                try await Task.sleep(for: pause)
                attempt += 1
                pause *= 2
            }
        }
    }

    private func take(_ saved: SavedSync?, owner: LibraryOwner) async throws -> SyncStep {
        guard let saved else { return try await startTitles(owner) }
        switch saved.stage {
            case .titles(let run): return try await checkTitles(owner, run: run, saved: saved)
            case .candidates: return try await findCandidates(owner, saved: saved)
            case .pages(let run): return try await checkPages(owner, run: run, saved: saved)
        }
    }

    // MARK: - 1. Titles

    private func startTitles(_ owner: LibraryOwner) async throws -> SyncStep {
        let toLookUp = try await catalog.notLookedUp(owner: owner)
        if toLookUp.isEmpty { return .done(SyncResult(rated: 0, total: 0)) }
        var seen = Set<String>()
        let titles = toLookUp.map(\.title).filter { seen.insert($0).inserted }
        let lookup = try await commonSense.start(titles: titles)
        return .next(
            SavedSync(
                stage: .titles(LookupRun(lookup: lookup, asked: titles.count)),
                rated: 0,
                total: toLookUp.count,
            )
        )
    }

    private func checkTitles(_ owner: LibraryOwner, run: LookupRun, saved: SavedSync) async throws
        -> SyncStep
    {
        try await Task.sleep(for: checkEvery)
        let progress = try await commonSense.check(lookup: run.lookup)
        // Titles already linked drop out of this list, so each check only saves new finds.
        let waiting = try await catalog.notLookedUp(owner: owner)
        let found = matched(waiting) { item in progress.matches.first { $0.isFor(item) } }
        try await catalog.saveCommonSense(baseUrl: owner.baseUrl, found: found, notFound: [])
        let rated = saved.rated + found.count
        switch await settling(run, progress: progress) {
            case .checkAgain(let next):
                return .next(SavedSync(stage: .titles(next), rated: rated, total: saved.total))
            case .settled:
                // What the search missed goes to the backup, which starts from nothing saved.
                try await catalog.clearCandidates(baseUrl: owner.baseUrl)
                if waiting.contains(where: { found[$0.itemId] == nil }) {
                    return .next(SavedSync(stage: .candidates, rated: rated, total: saved.total))
                }
                return .done(SyncResult(rated: rated, total: saved.total))
            case .endedEarly:
                throw CommonSenseSyncError(
                    description: "the lookup ended early; sync again for the rest"
                )
        }
    }

    // MARK: - 2. Pages: the backup

    /// Gathers candidate pages for the missed titles, saving after each one, then starts the run
    /// that reads them all.
    private func findCandidates(_ owner: LibraryOwner, saved: SavedSync) async throws -> SyncStep {
        // Beyond the cap: not tried this time; left unmarked, so the next sync tries them.
        let trying = Array(try await catalog.notLookedUp(owner: owner).prefix(maxBackupTitles))
        var candidates = try await catalog.candidates(baseUrl: owner.baseUrl)
        let pages = CandidatePages(model: model)
        for item in trying where candidates[item.itemId] == nil {
            try Task.checkCancellation()
            candidates[item.itemId] = await pages.forItem(item)
            try Task.checkCancellation()
            try await catalog.saveCandidates(baseUrl: owner.baseUrl, candidates: candidates)
        }
        let tryingIds = Set(trying.map(\.itemId))
        let wanted = candidates.filter { tryingIds.contains($0.key) }
        let result = SyncResult(rated: saved.rated, total: saved.total)
        if wanted.isEmpty { return .done(result) }
        try await catalog.saveCandidates(baseUrl: owner.baseUrl, candidates: wanted)
        var seen = Set<String>()
        let urls = trying.flatMap { wanted[$0.itemId] ?? [] }.filter { seen.insert($0).inserted }
        let lookup = try await commonSense.startPages(pages: urls)
        return .next(
            SavedSync(
                stage: .pages(LookupRun(lookup: lookup, asked: urls.count)),
                rated: saved.rated,
                total: saved.total,
            )
        )
    }

    private func checkPages(_ owner: LibraryOwner, run: LookupRun, saved: SavedSync) async throws
        -> SyncStep
    {
        try await Task.sleep(for: checkEvery)
        let progress = try await commonSense.check(lookup: run.lookup)
        let candidates = try await catalog.candidates(baseUrl: owner.baseUrl)
        let waiting = try await catalog.notLookedUp(owner: owner)
            .filter { candidates[$0.itemId] != nil }
        let byPage = Dictionary(
            progress.matches.map { (withoutSlash($0.review.url), $0) },
            uniquingKeysWith: { _, later in later },
        )
        // An item's candidates in order; the first page that's read and fits it.
        let found = matched(waiting) { item in
            (candidates[item.itemId] ?? []).lazy.compactMap { page in byPage[withoutSlash(page)] }
                .first { $0.review.fits(item) }
        }
        try await catalog.saveCommonSense(baseUrl: owner.baseUrl, found: found, notFound: [])
        let rated = saved.rated + found.count
        switch await settling(run, progress: progress) {
            case .checkAgain(let next):
                return .next(SavedSync(stage: .pages(next), rated: rated, total: saved.total))
            case .settled:
                try await catalog.saveCommonSense(
                    baseUrl: owner.baseUrl,
                    found: [:],
                    notFound: waiting.map(\.itemId).filter { found[$0] == nil },
                )
                try await catalog.clearCandidates(baseUrl: owner.baseUrl)
                return .done(SyncResult(rated: rated, total: saved.total))
            case .endedEarly:
                throw CommonSenseSyncError(
                    description: "the lookup ended early; sync again for the rest"
                )
        }
    }

    // MARK: - Shared

    /// Each item paired with its review, for those `findFor` finds one for.
    private func matched(_ items: [CatalogItem], findFor: (CatalogItem) -> CommonSenseMatch?)
        -> [String: CommonSenseReview]
    {
        Dictionary(
            items.compactMap { item in findFor(item).map { (item.itemId, $0.review) } },
            uniquingKeysWith: { first, _ in first },
        )
    }

    private func withoutSlash(_ url: String) -> String {
        var trimmed = Substring(url)
        while trimmed.hasSuffix("/") { trimmed = trimmed.dropLast() }
        return String(trimmed)
    }

    /// After a check: check again while the lookup runs; once it has finished (or has everything),
    /// stop it and check once more; on that one, settled.
    private func settling(_ run: LookupRun, progress: LookupProgress) async -> Settling {
        let allIn = progress.matches.count >= run.asked
        let finished = progress.state == .finished || allIn
        if progress.state == .running && !allIn { return .checkAgain(run) }
        if finished && !run.sawFinished {
            if progress.state == .running { try? await commonSense.stop(lookup: run.lookup) }
            var seen = run
            seen.sawFinished = true
            return .checkAgain(seen)
        }
        return finished ? .settled : .endedEarly
    }
}
