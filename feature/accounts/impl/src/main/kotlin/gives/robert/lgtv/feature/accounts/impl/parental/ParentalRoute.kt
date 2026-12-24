package gives.robert.lgtv.feature.accounts.impl.parental

import androidx.compose.runtime.Composable
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberScreen

/** Needs the signed-in user's graph (show it inside SignedIn). */
@Composable
fun ParentalRoute(navigator: Navigator) {
    val presenter = rememberPresenter<ParentalPresenter>()
    val screen = rememberScreen(presenter, navigator = navigator)
    ParentalScreen(screen = screen)
}
