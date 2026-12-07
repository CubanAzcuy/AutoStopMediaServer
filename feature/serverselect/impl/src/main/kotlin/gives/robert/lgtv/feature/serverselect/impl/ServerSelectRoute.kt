package gives.robert.lgtv.feature.serverselect.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import gives.robert.lgtv.feature.serverselect.api.ServerSelect
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

/** [key] can deep link to one server's users (see [ServerSelect.baseUrl]). */
@Composable
fun ServerSelectRoute(navigator: Navigator, key: ServerSelect) {
    val presenter = rememberPresenter<ServerSelectPresenter>()
    val host = rememberPresenterHost(presenter, initial = ServerSelectState(), navigator = navigator, key = key)
    val state by host.state.collectAsState()
    ServerSelectScreen(state = state)
}
