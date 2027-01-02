import CoreBasics
import CoreStorageApi
import DataLibraryApi
import SdkApi

/// Which titles this account is shown.
extension DefaultLibraryRepository {
    /// `titles` as this account sees them: allowed for its age, with its own watching (and
    /// Trakt's), fitting its time.
    func shown(_ titles: [MediaItem]) async throws -> [MediaItem] {
        try await time.keep(try await seen(titles))
    }

    /// Every step but the time one: what may be opened, whether or not it fits now.
    func seen(_ titles: [MediaItem]) async throws -> [MediaItem] {
        let adjusted = await trakt.adjust(try await watching.adjust(try await age.keep(titles)))
        if outsideLinks { return adjusted }
        return adjusted.map { title in
            var copy = title
            copy.remoteTrailers = []
            return copy
        }
    }

    func shownResult(_ result: ApiResult<[MediaItem]>, count: Int = .max) async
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
    func loadAll(_ ids: [String]) async throws -> [MediaItem] {
        try await shown(await lookUp(ids, atOnce: ids.count))
    }

    /// The titles allowed by hand above the server's ceiling that `matches` and aren't in `listed`
    /// (the server leaves them out of its lists), each asked for by id, which the ceiling doesn't
    /// limit. Nothing is asked when there are none.
    func allowedByHand(listed: [MediaItem], matches: (CatalogItem) -> Bool) async throws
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

    func oversample() -> Int { age.limits || time.limits ? Self.oversampleTimes : 1 }

    var overTheLimit: ApiError {
        .notSupported(what: "this title at this account's age limit")
    }

    func failed<Value>(_ error: any Error) -> ApiResult<Value> {
        .error(.unknown(cause: String(describing: error)))
    }

    func favorite(_ title: MediaItem, _ isFavorite: Bool) -> MediaItem {
        var copy = title
        copy.userData.isFavorite = isFavorite
        return copy
    }
}
