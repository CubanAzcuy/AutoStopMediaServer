package gives.robert.lgtv.feature.serveradd.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import gives.robert.lgtv.feature.serveradd.api.ServerAdd
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

/**
 * Adding a server (or, with [ServerAdd.baseUrl], a user to a saved one), start to finish. The
 * presenter starts the session itself once signed in, so there's nothing to hand back.
 */
@Composable
fun ServerAddRoute(navigator: Navigator, key: ServerAdd) {
    val presenter = rememberPresenter<ServerAddPresenter>()
    val host = rememberPresenterHost(presenter, initial = ServerAddState(), navigator = navigator, key = key)
    val state by host.state.collectAsState()
    ServerAddScreen(state = state)
}
