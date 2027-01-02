import CoreBasics
import CoreNavigation
import CorePresenter
import FeatureMainApi
import IntegrationsCommonSenseApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// Which sheet is open, and for which title.
enum CommonSenseSheet: Equatable {
    case actions(itemId: String)
    case address(itemId: String, address: String, notice: String?)
    case age(itemId: String)

    var itemId: String {
        switch self {
            case .actions(let itemId), .address(let itemId, _, _), .age(let itemId): itemId
        }
    }
}

/// A page linked by hand that's being read (`request` counts the asks); `seenReading`: it has been
/// seen going, so how it ends is this one's.
struct CommonSensePendingPage: Equatable {
    var itemId: String
    var request: Int
    var seenReading = false
}

/// What the page keeps.
struct CommonSenseKept: Equatable {
    var titles: [RatedTitle]?
    /// Only titles matching the search text and the kind are listed.
    var query = ""
    var kind = TitleKind.all
    var sheet: CommonSenseSheet?
    var notice: String?
    var pendingPage: CommonSensePendingPage?
    var requests = 0
}

extension CommonSenseKept {
    /// The title the open sheet is for.
    var openTitle: RatedTitle? {
        guard let itemId = sheet?.itemId else { return nil }
        return titles?.first { $0.itemId == itemId }
    }

    /// What's kept after an `event` that changes the page. The others (sync, an age, Back) change
    /// nothing here.
    func after(_ event: CommonSenseEvent) -> CommonSenseKept {
        var next = self
        switch event {
            case .queryChanged(let query): next.query = query
            case .kindPicked(let kind): next.kind = kind
            case .titleClicked(let itemId): next.sheet = .actions(itemId: itemId)
            // The review it's linked to, or the likeliest page.
            case .linkReviewClicked:
                if let title = openTitle {
                    let address =
                        title.reviewUrl ?? commonSenseReviewUrl(title.title, show: title.isShow)
                    next.sheet = .address(itemId: title.itemId, address: address, notice: nil)
                }
            case .setAgeClicked:
                if let open = sheet { next.sheet = .age(itemId: open.itemId) }
            case .addressChanged(let address):
                if case .address(let itemId, _, _) = sheet {
                    next.sheet = .address(itemId: itemId, address: address, notice: nil)
                }
            case .lookUpClicked:
                guard case .address(let itemId, let typed, _) = sheet else { break }
                if normalizedReviewUrl(typed) != nil {
                    let name = openTitle?.title ?? "it"
                    next.requests += 1
                    next.pendingPage = CommonSensePendingPage(
                        itemId: itemId,
                        request: next.requests,
                    )
                    next.sheet = nil
                    next.notice = "Looking up \(name)'s review: it updates here when it's read"
                } else {
                    next.sheet = .address(
                        itemId: itemId,
                        address: typed,
                        notice:
                            "That isn't a review page: it looks like commonsensemedia.org/movie-reviews/…",
                    )
                }
            case .sheetClosed: next.sheet = nil
            case .syncClicked, .clearAgeClicked, .agePicked, .backPressed: break
        }
        return next
    }
}
