import CorePresenter
import CoreStorageApi
import SwiftMultiplatformRuntime

/// A title's age: Common Sense's `review` (once a sync has found one), and `ownAge`, set by hand
/// (it wins).
struct AgeRating: Equatable {
    var review: CommonSenseReview?
    var ownAge: Int?
}

/// The age of `itemId` on the server at `baseUrl` (nil: not signed in yet), followed while the
/// screen is shown (from the database: a sync or an edit changes it).
func rememberAgeRating(_ catalog: any CatalogStore, baseUrl: String?, itemId: String) -> AgeRating {
    let server = baseUrl ?? ""
    let review = rememberRetained(key: [server, itemId]) { mutableStateOf(CommonSenseReview?.none) }
    let ownAge = rememberRetained(key: [server, itemId]) { mutableStateOf(Int?.none) }
    StartedEffect([server, itemId]) {
        if server.isEmpty { return }
        for await latest in catalog.observeCommonSense(baseUrl: server, itemId: itemId) {
            if Task.isCancelled { return }
            review.value = latest
        }
    }
    StartedEffect([server, itemId]) {
        if server.isEmpty { return }
        for await latest in catalog.observeOwnAge(baseUrl: server, itemId: itemId) {
            if Task.isCancelled { return }
            ownAge.value = latest
        }
    }
    return AgeRating(review: review.value, ownAge: ownAge.value)
}
