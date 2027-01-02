import CoreStorageApi
import SafeDI
import SwiftMultiplatformKeyValue

/// `CatalogStore` in the browser: a record per library (a user's movies, or shows), one per review
/// and one of all their ages, and per server its links, candidates and hand-set ages.
@Instantiable(fulfillingAdditionalTypes: [CatalogStore.self])
public final class WebCatalogStore: CatalogStore, Instantiable {
    /// In the links, what was looked up and has no review.
    private static let noReview = ""

    @Received let storageDatabase: StorageDatabase

    /// The database notes when each row was written; nothing reads that, so `now` is only here to
    /// be made as the database's store is.
    public init(
        storageDatabase: StorageDatabase,
        now: @escaping @Sendable () -> Int64 = currentTimeMillis,
    ) {
        self.storageDatabase = storageDatabase
    }

    public func saveLibrary(owner: LibraryOwner, kind: CatalogKind, items: [CatalogItem])
        async throws
    {
        let users: [SavedUser] = await storageDatabase.value(.users) ?? []
        guard users.contains(where: { $0.baseUrl == owner.baseUrl && $0.userId == owner.userId })
        else { throw UnsavedUser() }
        // One of each id, the last one said.
        let byId = Dictionary(
            items.map { item in (item.itemId, item) },
            uniquingKeysWith: { _, last in last },
        )
        let saved = byId.values.map { item in
            var item = item
            item.kind = kind
            return item
        }
        try await storageDatabase.changeRecord(Self.library(owner, kind), empty: [CatalogItem]()) {
            library in library = saved
        }
    }

    public func notLookedUp(owner: LibraryOwner) async throws -> [CatalogItem] {
        let links = try await Self.links(storageDatabase, owner.baseUrl)
        return try await Self.titles(storageDatabase, owner).filter { links[$0.itemId] == nil }
    }

    public func saveCommonSense(
        baseUrl: String,
        found: [String: CommonSenseReview],
        notFound: [String],
    ) async throws {
        var changes = found.values.map { review in
            StorageDatabase.edit(["review", review.url], empty: review) { saved in
                saved = Self.asKept(review)
            }
        }
        changes.append(
            StorageDatabase.edit(SharedRecord.reviewAges.key, empty: [String: Int]()) { ages in
                for review in found.values { ages[review.url] = review.ageRecommendation }
            }
        )
        changes.append(
            StorageDatabase.edit(["links", baseUrl], empty: [String: String]()) { links in
                for (itemId, review) in found { links[itemId] = review.url }
                for itemId in notFound { links[itemId] = Self.noReview }
            }
        )
        // Two titles may have one review: one change for it.
        var seen = Set<String>()
        changes = changes.filter { change in
            guard case .update(let key, _) = change else { return true }
            return seen.insert(key).inserted
        }
        try await storageDatabase.write(changes)
    }

    public func saveCandidates(baseUrl: String, candidates: [String: [String]]) async throws {
        try await storageDatabase.changeRecord(
            ["candidates", baseUrl],
            empty: [String: [String]](),
        ) { saved in saved = candidates }
    }

    public func candidates(baseUrl: String) async throws -> [String: [String]] {
        try await storageDatabase.record(["candidates", baseUrl]) ?? [:]
    }

    public func clearCandidates(baseUrl: String) async throws {
        try await storageDatabase.removeRecords(["candidates", baseUrl])
    }

    public func items(owner: LibraryOwner, itemIds: [String]) async throws -> [CatalogItem] {
        let titles = try await Self.titles(storageDatabase, owner)
        let byId = Dictionary(
            titles.map { title in (title.itemId, title) },
            uniquingKeysWith: { first, _ in first },
        )
        return itemIds.compactMap { byId[$0] }
    }

    public func runtimes(owner: LibraryOwner) async throws -> [String: Int64] {
        let titles = try await Self.titles(storageDatabase, owner)
        return Dictionary(
            titles.compactMap { title in title.runtimeMs.map { (title.itemId, $0) } },
            uniquingKeysWith: { first, _ in first },
        )
    }

    public func ageFacts(owner: LibraryOwner) async throws -> [String: AgeFacts] {
        let ratings = try await Self.ratings(storageDatabase, owner)
        return Dictionary(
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
            uniquingKeysWith: { first, _ in first },
        )
    }

    public func observeRatings(owner: LibraryOwner) -> AsyncStream<[CatalogRating]> {
        let database = storageDatabase
        return database.observedValues { try await Self.ratings(database, owner) }
    }

    public func setOwnAge(baseUrl: String, itemId: String, age: Int?) async throws {
        try await storageDatabase.changeRecord(["ownAges", baseUrl], empty: [String: Int]()) {
            ages in ages[itemId] = age
        }
    }

    public func observeOwnAge(baseUrl: String, itemId: String) -> AsyncStream<Int?> {
        let database = storageDatabase
        return database.observedValues { try await Self.ownAges(database, baseUrl)[itemId] }
    }

    public func observeCommonSense(baseUrl: String, itemId: String) -> AsyncStream<
        CommonSenseReview?
    > {
        let database = storageDatabase
        return database.observedValues {
            guard let url = try await Self.links(database, baseUrl)[itemId], url != Self.noReview
            else { return nil }
            return try await database.record(["review", url], as: CommonSenseReview.self)
        }
    }

    private static func library(_ owner: LibraryOwner, _ kind: CatalogKind) -> [String] {
        ["library", owner.baseUrl, owner.userId, kind == .show ? "show" : "movie"]
    }

    /// The owner's saved movies and shows, A–Z as the database orders them (by their bytes).
    private static func titles(_ database: StorageDatabase, _ owner: LibraryOwner) async throws
        -> [CatalogItem]
    {
        let movies: [CatalogItem] = try await database.record(library(owner, .movie)) ?? []
        let shows: [CatalogItem] = try await database.record(library(owner, .show)) ?? []
        return (movies + shows)
            .sorted { $0.sortName.utf8.lexicographicallyPrecedes($1.sortName.utf8) }
    }

    private static func links(_ database: StorageDatabase, _ baseUrl: String) async throws
        -> [String: String]
    {
        try await database.record(["links", baseUrl]) ?? [:]
    }

    private static func ownAges(_ database: StorageDatabase, _ baseUrl: String) async throws
        -> [String: Int]
    {
        try await database.record(["ownAges", baseUrl]) ?? [:]
    }

    private static func ratings(_ database: StorageDatabase, _ owner: LibraryOwner) async throws
        -> [CatalogRating]
    {
        let links = try await links(database, owner.baseUrl)
        let ownAges = try await ownAges(database, owner.baseUrl)
        let reviewAges: [String: Int] = await database.value(.reviewAges) ?? [:]
        return try await titles(database, owner)
            .map { title in
                let link = links[title.itemId]
                let url = link == noReview ? nil : link
                return CatalogRating(
                    item: title,
                    lookedUp: link != nil,
                    reviewUrl: url,
                    commonSenseAge: url.flatMap { reviewAges[$0] },
                    ownAge: ownAges[title.itemId],
                )
            }
    }

    /// As the database gives a review back: each content area once, in the order Common Sense lists
    /// them.
    private static func asKept(_ review: CommonSenseReview) -> CommonSenseReview {
        var kept = review
        kept.contentAreas = ContentArea.allCases.compactMap { area in
            review.contentAreas.last { $0.area == area }
        }
        return kept
    }
}

/// A library was saved for a user who isn't.
struct UnsavedUser: Error, Equatable {}
