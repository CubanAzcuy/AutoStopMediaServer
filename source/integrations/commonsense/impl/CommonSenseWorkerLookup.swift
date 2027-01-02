import CoreAiApi
import CoreStorageApi
import IntegrationsCommonSenseApi
import SwiftMultiplatformHttp

/// The lookup's steps: titles, candidate pages and the pages themselves.
extension CommonSenseWorker {
    func checkTitles(_ owner: LibraryOwner, run: LookupRun, saved: SavedSync) async throws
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

    /// Gathers candidate pages for the missed titles, saving after each one, then starts the run
    /// that reads them all.
    func findCandidates(_ owner: LibraryOwner, saved: SavedSync) async throws -> SyncStep {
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

    func checkPages(_ owner: LibraryOwner, run: LookupRun, saved: SavedSync) async throws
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
