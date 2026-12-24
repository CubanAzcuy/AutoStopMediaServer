package gives.robert.lgtv.feature.commonsense.impl

import androidx.compose.runtime.Composable
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberScreen

/** Needs the signed-in user's graph (show it inside SignedIn). */
@Composable
fun CommonSenseRoute(navigator: Navigator) {
    val presenter = rememberPresenter<CommonSensePresenter>()
    val screen = rememberScreen(presenter, navigator = navigator)
    CommonSenseScreen(screen = screen)
}
