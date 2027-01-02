/// The pictures that have been had, up to a limit of bytes. One that is on the page is never let go
/// of; of the others the one unused longest goes first. Who asks for the same picture at the same
/// time shares one request, which ends when none of them wants it any more.
@MainActor
public final class PictureCache {
    private struct Entry {
        var picture: FetchedPicture
        var holders: Int
        var used: Int
    }
    private struct Loading {
        var task: Task<FetchedPicture, Error>
        var waiting: Set<Int> = []
    }

    private let fetcher: any PictureFetcher
    private let limit: Int
    private var entries: [PictureSource: Entry] = [:]
    private var loading: [PictureSource: Loading] = [:]
    private var total = 0
    private var clock = 0

    public init(fetcher: any PictureFetcher, limit: Int) {
        self.fetcher = fetcher
        self.limit = limit
    }

    /// The picture, held until `giveBack`. Cancelling the task stops waiting, and throws.
    public func take(_ source: PictureSource) async throws -> FetchedPicture {
        if entries[source] != nil { return hold(source) }
        // A request that everybody had left is not joined.
        var shared =
            loading[source].flatMap { $0.task.isCancelled ? nil : $0 }
            ?? Loading(task: Task { [fetcher] in try await fetcher.fetch(source) })
        clock += 1
        let waiter = clock
        shared.waiting.insert(waiter)
        loading[source] = shared
        let task = shared.task
        let result = await withTaskCancellationHandler {
            await task.result
        } onCancel: {
            Task { @MainActor in self.leave(source, task, waiter) }
        }
        let isCurrent = loading[source]?.task == task
        if isCurrent { loading[source]?.waiting.remove(waiter) }
        // What was cleared while it loaded is not kept.
        if isCurrent, case .success(let picture) = result, entries[source] == nil {
            clock += 1
            entries[source] = Entry(picture: picture, holders: 0, used: clock)
            total += picture.bytes
        }
        if isCurrent, loading[source]?.waiting.isEmpty == true { loading[source] = nil }
        if Task.isCancelled {
            trim()
            throw CancellationError()
        }
        if entries[source] != nil { return hold(source) }
        _ = try result.get()
        throw CancellationError()
    }

    /// The picture `take` gave is no longer shown.
    public func giveBack(_ source: PictureSource) {
        guard let holders = entries[source]?.holders, holders > 0 else { return }
        entries[source]?.holders = holders - 1
        trim()
    }

    /// Lets go of every picture, as on signing out, and stops what is loading.
    public func clear() {
        for shared in loading.values {
            shared.task.cancel()
            Task { [fetcher] in
                if let picture = try? await shared.task.value { fetcher.release(picture) }
            }
        }
        loading = [:]
        for entry in entries.values { fetcher.release(entry.picture) }
        entries = [:]
        total = 0
    }

    private func hold(_ source: PictureSource) -> FetchedPicture {
        clock += 1
        guard var entry = entries[source] else {
            preconditionFailure("Only a picture the cache has is held")
        }
        entry.holders += 1
        entry.used = clock
        entries[source] = entry
        let picture = entry.picture
        trim()
        return picture
    }

    private func leave(_ source: PictureSource, _ task: Task<FetchedPicture, Error>, _ waiter: Int)
    {
        guard loading[source]?.task == task else { return }
        loading[source]?.waiting.remove(waiter)
        if loading[source]?.waiting.isEmpty == true { task.cancel() }
    }

    private func trim() {
        while total > limit {
            let unused = entries.filter { $0.value.holders == 0 && loading[$0.key] == nil }
            guard let oldest = unused.min(by: { $0.value.used < $1.value.used }) else { return }
            entries[oldest.key] = nil
            total -= oldest.value.picture.bytes
            fetcher.release(oldest.value.picture)
        }
    }
}
