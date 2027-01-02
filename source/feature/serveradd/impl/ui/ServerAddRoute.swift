import CoreNavigation
import CorePresenter
import FeatureServerAddApi
import SafeDI
import SwiftMultiplatformRuntime

/// Adding a server (or, with `ServerAdd.baseUrl`, a user to a saved one), start to finish. The
/// presenter starts the session itself once signed in and opens Home, so there's nothing to hand
/// back. `canLeave`: there is a screen under this one.
@Composable
public func ServerAddRoute(
    key: ServerAdd,
    navigator: any Navigator,
    presenters: Instantiator<ServerAddPresenter>,
    canLeave: Bool,
) {
    ServerAddScreen(
        rememberPresenter { presenters.instantiate(key) }.present(navigator: navigator),
        canLeave: canLeave,
    )
}
