import CoreNavigation
import CorePresenter
import CoreStorageApi
import CoreUILogic
import DataLibraryApi
import FeatureDetailsApi
import FeatureMainApi
import FeaturePlayerApi
import IntegrationsCommonSenseApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// The sheet open over the page. Common Sense: its breakdown, or without a review yet, linking its page.
enum DetailsOpenSheet: Equatable { case overview, mediaInfo, commonSense }

/// What the page keeps.
struct DetailsKept: Equatable {
    var page: DetailsPage?
    var error: String?
    var notice: String?
    /// Turns false if the server says it has none (Plex).
    var favoritesSupported = true
    var sheet: DetailsOpenSheet?
    /// The address being typed to link its page by hand (nil: not started, use the guess).
    var linkAddress: String?
    var linkNotice: String?

    mutating func changeUserData(_ change: (inout UserData) -> Void) {
        guard var page else { return }
        change(&page.item.userData)
        self.page = page
    }
}

/// One load of the page: of whose session, which title, and the how-many-th try.
struct DetailsLoad: Hashable {
    var session: ObjectIdentifier
    var itemId: String
    var attempt: Int
}

/// Something to play: the `player` for it, how long it has to go (`length`; nil: unknown), and where the title stopped before (`resume`; nil:
/// nowhere to go back from).
struct DetailsStart {
    var player: TitlePlayer
    var length: Duration?
    var resume: Duration?
}

/// The likeliest review page for `item`, to start the address from.
func guessedPage(_ item: MediaItem) -> String { commonSenseReviewUrl(item.name, show: item.type == .series) }
