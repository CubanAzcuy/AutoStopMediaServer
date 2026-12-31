import CoreNavigation
import CorePresenter
import FeatureMainApi
import Foundation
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

/// A page linked by hand that's being read (`request` counts the asks); `seenReading`: it has been seen going, so how it ends is this one's.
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
