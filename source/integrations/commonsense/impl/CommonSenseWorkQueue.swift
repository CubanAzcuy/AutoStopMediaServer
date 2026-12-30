import CoreStorageApi
import CoreBasics
import IntegrationsCommonSenseApi
import SdkApi

/// The syncs and page reads under way, app-wide (the Kotlin app hands them to WorkManager): they belong to the library's owner, not to the
/// screen or the session, so they carry on across switching accounts. One sync at a time per owner, one page read per title.
final class CommonSenseWorkQueue: @unchecked Sendable {
    private struct Sync {
        var progress = StateHolder(SyncProgress.idle)
        var task: Task<Void, Never>?
    }

    private struct Page {
        var lookup = StateHolder(PageLookup.none)
        var task: Task<Void, Never>?
        /// Counts the reads asked for: a replaced one says nothing any more.
        var number = 0
    }

    private let worker: CommonSenseWorker
    private let lock = NSLock()
    private var syncs: [LibraryOwner: Sync] = [:]
    private var pages: [String: Page] = [:]

    init(worker: CommonSenseWorker) {
        self.worker = worker
    }

    func progress(_ owner: LibraryOwner) -> StateHolder<SyncProgress> {
        lock.withLock { syncEntry(owner).progress }
    }

    /// Starts a sync, unless one is running. `load` gets the library saved first and says why it couldn't.
    func start(_ owner: LibraryOwner, load: @escaping @Sendable () async -> String?) {
        lock.withLock {
            var sync = syncEntry(owner)
            if case .running = sync.progress.value { return }
            let progress = sync.progress
            progress.value = .running(rated: 0, total: 0)
            sync.task = Task { [worker] in
                if let failure = await load() {
                    progress.value = .failed(reason: "couldn't load your library: \(failure)")
                    return
                }
                do {
                    let result = try await worker.sync(owner: owner) { rated, total in
                        progress.value = .running(rated: rated, total: total)
                    }
                    progress.value = .done(rated: result.rated, total: result.total)
                } catch is CancellationError {
                    progress.value = .idle
                } catch {
                    progress.value = .failed(reason: String(describing: error))
                }
            }
            syncs[owner] = sync
        }
    }

    func resume(_ owner: LibraryOwner) {
        Task {
            if await worker.hasUnfinishedSync(owner: owner) { start(owner, load: { nil }) }
        }
    }

    func pageLookup(_ owner: LibraryOwner, itemId: String) -> StateHolder<PageLookup> {
        lock.withLock { pageEntry(CommonSenseWorker.pageWorkName(owner, itemId: itemId)).lookup }
    }

    /// Reads `pageUrl` for `itemId`, in place of a read still going for it.
    func linkPage(_ owner: LibraryOwner, itemId: String, pageUrl: String) {
        let work = CommonSenseWorker.pageWorkName(owner, itemId: itemId)
        lock.withLock {
            var page = pageEntry(work)
            page.task?.cancel()
            page.number += 1
            let number = page.number
            page.lookup.value = .reading
            page.task = Task { [worker] in
                do {
                    try await worker.readPage(owner: owner, itemId: itemId, pageUrl: pageUrl)
                    finish(work, number: number, with: .read)
                } catch is CancellationError {
                    finish(work, number: number, with: .none)
                } catch {
                    finish(work, number: number, with: .failed(reason: String(describing: error)))
                }
            }
            pages[work] = page
        }
    }

    /// Stops everything, keeping its place.
    func cancelAll() {
        let tasks = lock.withLock { syncs.values.compactMap(\.task) + pages.values.compactMap(\.task) }
        for task in tasks { task.cancel() }
    }

    private func finish(_ work: String, number: Int, with lookup: PageLookup) {
        lock.withLock {
            guard let page = pages[work], page.number == number else { return }
            page.lookup.value = lookup
        }
    }

    /// Call it with the lock held.
    private func syncEntry(_ owner: LibraryOwner) -> Sync {
        if let sync = syncs[owner] { return sync }
        let sync = Sync()
        syncs[owner] = sync
        return sync
    }

    /// Call it with the lock held.
    private func pageEntry(_ work: String) -> Page {
        if let page = pages[work] { return page }
        let page = Page()
        pages[work] = page
        return page
    }
}
