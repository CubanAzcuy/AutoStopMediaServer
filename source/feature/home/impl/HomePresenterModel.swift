import CoreNavigation
import CorePresenter
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import FeatureSearchApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime

/// One load of the feed: of whose session, and the how-many-th try.
struct HomeLoad: Hashable {
    var session: ObjectIdentifier
    var attempt: Int
}

/// The last cards made and what they were made from. Used on the main thread.
final class HomeMadeCards {
    var feed: HomeFeed?
    var available: [Bool] = []
    var stage: HomeStage?
}
