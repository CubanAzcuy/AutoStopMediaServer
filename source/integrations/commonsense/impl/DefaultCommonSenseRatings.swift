import CoreStorageApi
import IntegrationsCommonSenseApi
import SdkSession

/// `CommonSenseRatings` from the database, for the signed-in server (the library is the owner's).
struct DefaultCommonSenseRatings: CommonSenseRatings {
    let active: AccountSession
    let catalog: any CatalogStore

    func review(itemId: String) -> AsyncStream<CommonSenseReview?> {
        catalog.observeCommonSense(baseUrl: active.baseUrl, itemId: itemId)
    }

    func ownAge(itemId: String) -> AsyncStream<Int?> {
        catalog.observeOwnAge(baseUrl: active.baseUrl, itemId: itemId)
    }

    /// Only the owner sets ages: a sub account's call does nothing.
    func setOwnAge(itemId: String, age: Int?) async throws {
        if case .owner = active {
            try await catalog.setOwnAge(baseUrl: active.baseUrl, itemId: itemId, age: age)
        }
    }

    func library() -> AsyncStream<[RatedTitle]> {
        let ratings = catalog.observeRatings(
            owner: LibraryOwner(baseUrl: active.baseUrl, userId: active.user?.id ?? "")
        )
        return AsyncStream { continuation in
            let reading = Task {
                for await saved in ratings { continuation.yield(saved.map(ratedTitle)) }
                continuation.finish()
            }
            continuation.onTermination = { _ in reading.cancel() }
        }
    }

    private func ratedTitle(_ rating: CatalogRating) -> RatedTitle {
        RatedTitle(
            itemId: rating.item.itemId,
            title: rating.item.title,
            year: rating.item.year,
            isShow: rating.item.kind == .show,
            state: rating.reviewUrl != nil ? .rated : rating.lookedUp ? .notFound : .notLookedUp,
            age: rating.commonSenseAge,
            reviewUrl: rating.reviewUrl,
            officialRating: rating.item.officialRating,
            ownAge: rating.ownAge,
            sortName: rating.item.sortName,
        )
    }
}
