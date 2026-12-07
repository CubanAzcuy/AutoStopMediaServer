package gives.robert.lgtv.feature.accounts.impl.parental

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

/** Needs the signed-in user's graph (show it inside SignedIn). */
@Composable
fun ParentalRoute(navigator: Navigator) {
    val presenter = rememberPresenter<ParentalPresenter>()
    val host = rememberPresenterHost(presenter, initial = ParentalState(), navigator = navigator)
    val state by host.state.collectAsState()
    ParentalScreen(state = state)
}
