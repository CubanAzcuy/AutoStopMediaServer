import CoreNavigation
import CorePresenter
import CoreStorageApi
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// The title, why it couldn't be loaded the last time (the one shown before stays), and why the
/// last OK on Play didn't play it (`notice`).
struct OverviewKept: Equatable {
    var title: OverviewTitle?
    var error: String?
    var notice: String?
}

/// One load: of whose session, which title, and the how-many-th try.
struct OverviewLoad: Hashable {
    var session: ObjectIdentifier
    var itemId: String
    var attempt: Int
}
