package gives.robert.lgtv.feature.commonsense.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

/** Needs the signed-in user's graph (show it inside SignedIn). */
@Composable
fun CommonSenseRoute(navigator: Navigator) {
    val presenter = rememberPresenter<CommonSensePresenter>()
    val host = rememberPresenterHost(presenter, initial = CommonSenseState(), navigator = navigator)
    val state by host.state.collectAsState()
    CommonSenseScreen(state = state)
}
