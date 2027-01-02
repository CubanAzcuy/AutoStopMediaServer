import CoreStorageApi

/// What the rules read of the owner's saved library (`catalog`, as `owner`), kept in memory for the
/// session: read on first use, then again whenever the store says it changed (a sync, an age set by
/// hand). Nothing is read for an account with no limits.
actor SavedCatalog {
    /// The saved library couldn't be read.
    struct Unreadable: Error {}

    /// One read of the saved library.
    private struct Saved: Sendable {
        var ageFacts: [String: AgeFacts]
        var runtimes: [String: Int64]
        var setByHand: [CatalogRating]
    }

    private let catalog: any CatalogStore
    private let owner: LibraryOwner
    /// Nil until the first read is in.
    private var latest: Saved?
    private var reading: Task<Void, Never>?
    private var waiting: [CheckedContinuation<Saved, any Error>] = []

    init(catalog: any CatalogStore, owner: LibraryOwner) {
        self.catalog = catalog
        self.owner = owner
    }

    deinit { reading?.cancel() }

    /// Each saved title's age facts, by item id.
    func ageFacts() async throws -> [String: AgeFacts] { try await saved().ageFacts }

    /// Each saved title's length in milliseconds, by item id (those the server gave one).
    func runtimes() async throws -> [String: Int64] { try await saved().runtimes }

    /// The saved titles with an age set by hand.
    func setByHand() async throws -> [CatalogRating] { try await saved().setByHand }

    private func saved() async throws -> Saved {
        if let latest { return latest }
        if reading == nil {
            let changes = catalog.observeRatings(owner: owner)
            reading = Task { [weak self] in
                for await ratings in changes { await self?.take(ratings) }
                await self?.ended()
            }
        }
        return try await withCheckedThrowingContinuation { waiting.append($0) }
    }

    private func take(_ ratings: [CatalogRating]) {
        let next = savedFrom(ratings)
        latest = next
        for reader in waiting { reader.resume(returning: next) }
        waiting = []
    }

    /// The store stopped telling (it failed): what was read may be out of date, so it is read again
    /// at the next use.
    private func ended() {
        latest = nil
        reading = nil
        for reader in waiting { reader.resume(throwing: Unreadable()) }
        waiting = []
    }

    private func savedFrom(_ ratings: [CatalogRating]) -> Saved {
        Saved(
            ageFacts: Dictionary(
                ratings.map { rating in
                    (
                        rating.item.itemId,
                        AgeFacts(
                            officialRating: rating.item.officialRating,
                            commonSenseAge: rating.commonSenseAge,
                            ownAge: rating.ownAge,
                        ),
                    )
                },
                uniquingKeysWith: { _, last in last },
            ),
            runtimes: Dictionary(
                ratings.compactMap { rating in
                    rating.item.runtimeMs.map { (rating.item.itemId, $0) }
                },
                uniquingKeysWith: { _, last in last },
            ),
            setByHand: ratings.filter { $0.ownAge != nil },
        )
    }
}
