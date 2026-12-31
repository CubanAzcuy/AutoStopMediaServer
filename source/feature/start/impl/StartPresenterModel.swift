import CoreNavigation
import CorePresenter
import CoreUILogic
import FeatureAccountsApi
import FeatureMainApi
import FeatureServerAddApi
import FeatureStartApi
import SafeDI
import SwiftMultiplatformRuntime

/// How far the log has got: whole `lines`, then `characters` of the next.
struct StartTyped: Equatable {
    var lines = 0
    var characters = 0
}

/// OK, kept for the typing to see: it is read between frames and never drawn.
final class StartSkipRequest {
    var isAsked = false
}
