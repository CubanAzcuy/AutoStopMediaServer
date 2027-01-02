import CoreStorageApi
import GRDB
import GRDBSq
import SafeDI

/// Ratings and ages: what is observed, and a parent's own age for a title.
extension SqlCatalogStore {
    public func observeRatings(owner: LibraryOwner) -> AsyncStream<[CatalogRating]> {
        storageDatabase.observedValues { db in
            try LibraryItemQueries.selectRatings(base_url: owner.baseUrl, user_id: owner.userId)
                .fetchAll(db)
                .map { row in
                    CatalogRating(
                        item: ItemColumns(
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
                        .item,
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
}
