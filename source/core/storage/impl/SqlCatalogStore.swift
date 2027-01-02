import CoreStorageApi
import GRDB
import GRDBSq
import SafeDI

/// `CatalogStore` on the app's SQLite database (LibraryItem.sq, CommonSense.sq).
@Instantiable(fulfillingAdditionalTypes: [CatalogStore.self])
public final class SqlCatalogStore: CatalogStore, Instantiable {
    /// Between genres in the genres column (a genre never contains it).
    private static let genreSeparator: Character = "|"

    @Received let storageDatabase: StorageDatabase
    private let now: @Sendable () -> Int64

    public init(
        storageDatabase: StorageDatabase,
        now: @escaping @Sendable () -> Int64 = currentTimeMillis,
    ) {
        self.storageDatabase = storageDatabase
        self.now = now
    }

    public func saveLibrary(owner: LibraryOwner, kind: CatalogKind, items: [CatalogItem])
        async throws
    {
        let time = now()
        try await storageDatabase.writer.write { db in
            for item in items {
                try LibraryItemQueries.upsert(
                    db,
                    base_url: owner.baseUrl,
                    user_id: owner.userId,
                    item_id: item.itemId,
                    kind: Self.code(item.kind),
                    title: item.title,
                    sort_name: item.sortName,
                    year: item.year.map { Int64($0) },
                    overview: item.overview,
                    genres: item.genres.joined(separator: String(Self.genreSeparator)),
                    official_rating: item.officialRating,
                    poster_url: item.posterUrl,
                    updated_at: time,
                    runtime_ms: item.runtimeMs,
                )
            }
            try LibraryItemQueries.deleteNotSeenSince(
                db,
                base_url: owner.baseUrl,
                user_id: owner.userId,
                kind: Self.code(kind),
                updated_at: time,
            )
        }
    }

    public func notLookedUp(owner: LibraryOwner) async throws -> [CatalogItem] {
        try await storageDatabase.writer.read { db in
            try LibraryItemQueries.selectNotLookedUp(
                base_url: owner.baseUrl,
                user_id: owner.userId,
            )
            .fetchAll(db)
            .map { row in
                Self.item(
                    itemId: row.itemId,
                    kind: row.kind,
                    title: row.title,
                    sortName: row.sortName,
                    year: row.year,
                    overview: row.overview,
                    genres: row.genres,
                    officialRating: row.officialRating,
                    posterUrl: row.posterUrl,
                    runtimeMs: row.runtimeMs,
                )
            }
        }
    }

    public func saveCommonSense(
        baseUrl: String,
        found: [String: CommonSenseReview],
        notFound: [String],
    ) async throws {
        let time = now()
        try await storageDatabase.writer.write { db in
            for (itemId, review) in found {
                try Self.saveReview(db, review: review, fetchedAt: time)
                try CommonSenseQueries.link(
                    db,
                    base_url: baseUrl,
                    item_id: itemId,
                    review_url: review.url,
                    linked_at: time,
                )
            }
            for itemId in notFound {
                try CommonSenseQueries.link(
                    db,
                    base_url: baseUrl,
                    item_id: itemId,
                    review_url: nil,
                    linked_at: time,
                )
            }
        }
    }

    public func saveCandidates(baseUrl: String, candidates: [String: [String]]) async throws {
        try await storageDatabase.writer.write { db in
            try CommonSenseQueries.clearCandidates(db, base_url: baseUrl)
            for (itemId, pages) in candidates {
                for page in pages {
                    try CommonSenseQueries.addCandidate(
                        db,
                        base_url: baseUrl,
                        item_id: itemId,
                        page_url: page,
                    )
                }
            }
        }
    }

    public func candidates(baseUrl: String) async throws -> [String: [String]] {
        try await storageDatabase.writer.read { db in
            let rows = try CommonSenseQueries.selectCandidates(base_url: baseUrl).fetchAll(db)
            return Dictionary(grouping: rows, by: \.itemId)
                .mapValues { group in group.map(\.pageUrl) }
        }
    }

    public func clearCandidates(baseUrl: String) async throws {
        try await storageDatabase.writer.write { db in
            try CommonSenseQueries.clearCandidates(db, base_url: baseUrl)
        }
    }

    public func items(owner: LibraryOwner, itemIds: [String]) async throws -> [CatalogItem] {
        try await storageDatabase.writer.read { db in
            try itemIds.compactMap { itemId in
                try LibraryItemQueries.selectOne(
                    base_url: owner.baseUrl,
                    user_id: owner.userId,
                    item_id: itemId,
                )
                .fetchOne(db)
                .map { row in
                    Self.item(
                        itemId: row.itemId,
                        kind: row.kind,
                        title: row.title,
                        sortName: row.sortName,
                        year: row.year,
                        overview: row.overview,
                        genres: row.genres,
                        officialRating: row.officialRating,
                        posterUrl: row.posterUrl,
                        runtimeMs: row.runtimeMs,
                    )
                }
            }
        }
    }

    public func runtimes(owner: LibraryOwner) async throws -> [String: Int64] {
        try await storageDatabase.writer.read { db in
            let rows =
                try LibraryItemQueries.selectRuntimes(
                    base_url: owner.baseUrl,
                    user_id: owner.userId,
                )
                .fetchAll(db)
            return Dictionary(
                uniqueKeysWithValues: rows.compactMap { row in
                    row.runtimeMs.map { (row.itemId, $0) }
                }
            )
        }
    }

    public func ageFacts(owner: LibraryOwner) async throws -> [String: AgeFacts] {
        try await storageDatabase.writer.read { db in
            let rows =
                try LibraryItemQueries.selectAgeFacts(
                    base_url: owner.baseUrl,
                    user_id: owner.userId,
                )
                .fetchAll(db)
            return Dictionary(
                uniqueKeysWithValues: rows.map { row in
                    (
                        row.itemId,
                        AgeFacts(
                            officialRating: row.officialRating,
                            commonSenseAge: row.ageRecommendation.map { Int($0) },
                            ownAge: row.ownAge.map { Int($0) },
                        ),
                    )
                }
            )
        }
    }

    public func observeRatings(owner: LibraryOwner) -> AsyncStream<[CatalogRating]> {
        storageDatabase.observedValues { db in
            try LibraryItemQueries.selectRatings(base_url: owner.baseUrl, user_id: owner.userId)
                .fetchAll(db)
                .map { row in
                    CatalogRating(
                        item: Self.item(
                            itemId: row.itemId,
                            kind: row.kind,
                            title: row.title,
                            sortName: row.sortName,
                            year: row.year,
                            overview: row.overview,
                            genres: row.genres,
                            officialRating: row.officialRating,
                            posterUrl: row.posterUrl,
                            runtimeMs: row.runtimeMs,
                        ),
                        lookedUp: row.lookedUp,
                        reviewUrl: row.reviewUrl,
                        commonSenseAge: row.ageRecommendation.map { Int($0) },
                        ownAge: row.ownAge.map { Int($0) },
                    )
                }
        }
    }

    public func setOwnAge(baseUrl: String, itemId: String, age: Int?) async throws {
        let time = now()
        try await storageDatabase.writer.write { db in
            if let age {
                try LibraryItemQueries.setOwnAge(
                    db,
                    base_url: baseUrl,
                    item_id: itemId,
                    age: Int64(age),
                    set_at: time,
                )
            } else {
                try LibraryItemQueries.clearOwnAge(db, base_url: baseUrl, item_id: itemId)
            }
        }
    }

    public func observeOwnAge(baseUrl: String, itemId: String) -> AsyncStream<Int?> {
        storageDatabase.observedValues { db in
            try LibraryItemQueries.selectOwnAge(base_url: baseUrl, item_id: itemId).fetchOne(db)
                .map { Int($0.age) }
        }
    }

    public func observeCommonSense(baseUrl: String, itemId: String) -> AsyncStream<
        CommonSenseReview?
    > {
        storageDatabase.observedValues { db in
            try CommonSenseQueries.selectForItem(base_url: baseUrl, item_id: itemId).fetchOne(db)
                .map { row in
                    CommonSenseReview(
                        url: row.url,
                        title: row.title,
                        year: row.year.map { Int($0) },
                        mediaType: row.mediaType,
                        ageRecommendation: row.ageRecommendation.map { Int($0) },
                        officialRating: row.officialRating,
                        overallRating: row.overallRating.map { Int($0) },
                        parentsSay: row.parentsSay.map { Int($0) },
                        kidsSay: row.kidsSay.map { Int($0) },
                        verdict: row.verdict,
                        contentAreas: Self.contentAreas([
                            (.positiveMessages, row.positiveMessages),
                            (.positiveRoleModels, row.positiveRoleModels),
                            (.diverseRepresentations, row.diverseRepresentations),
                            (.violence, row.violence), (.sex, row.sex),
                            (.language, row.language), (.consumerism, row.consumerism),
                            (.drinkingDrugsSmoking, row.drinkingDrugsSmoking),
                        ]),
                    )
                }
        }
    }

    private static func saveReview(_ db: Database, review: CommonSenseReview, fetchedAt: Int64)
        throws
    {
        try CommonSenseQueries.upsertReview(
            db,
            url: review.url,
            title: review.title,
            year: review.year.map { Int64($0) },
            media_type: review.mediaType,
            age_recommendation: review.ageRecommendation.map { Int64($0) },
            official_rating: review.officialRating,
            overall_rating: review.overallRating.map { Int64($0) },
            parents_say: review.parentsSay.map { Int64($0) },
            kids_say: review.kidsSay.map { Int64($0) },
            verdict: review.verdict,
            positive_messages: level(review, .positiveMessages),
            positive_role_models: level(review, .positiveRoleModels),
            diverse_representations: level(review, .diverseRepresentations),
            violence: level(review, .violence),
            sex: level(review, .sex),
            language: level(review, .language),
            consumerism: level(review, .consumerism),
            drinking_drugs_smoking: level(review, .drinkingDrugsSmoking),
            fetched_at: fetchedAt,
        )
    }

    private static func level(_ review: CommonSenseReview, _ area: ContentArea) -> Int64? {
        review.contentAreas.last { $0.area == area }.map { Int64($0.level) }
    }

    private static func contentAreas(_ columns: [(ContentArea, Int64?)]) -> [ContentAreaLevel] {
        columns.compactMap { area, level in
            level.map { ContentAreaLevel(area: area, level: Int($0)) }
        }
    }

    private static func code(_ kind: CatalogKind) -> String {
        switch kind {
            case .movie: return "movie"
            case .show: return "show"
        }
    }

    private static func item(
        itemId: String,
        kind: String,
        title: String,
        sortName: String,
        year: Int64?,
        overview: String?,
        genres: String,
        officialRating: String?,
        posterUrl: String?,
        runtimeMs: Int64?,
    ) -> CatalogItem {
        CatalogItem(
            itemId: itemId,
            kind: kind == "show" ? .show : .movie,
            title: title,
            sortName: sortName,
            year: year.map { Int($0) },
            overview: overview,
            genres: genres.split(separator: genreSeparator).map(String.init),
            officialRating: officialRating,
            posterUrl: posterUrl,
            runtimeMs: runtimeMs,
        )
    }
}
