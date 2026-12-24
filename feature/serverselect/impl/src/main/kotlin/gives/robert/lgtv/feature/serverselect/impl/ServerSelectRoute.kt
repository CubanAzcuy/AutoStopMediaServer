package gives.robert.lgtv.feature.serverselect.impl

import androidx.compose.runtime.Composable
import gives.robert.lgtv.feature.serverselect.api.ServerSelect
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberScreen

/** [key] can deep link to one server's users (see [ServerSelect.baseUrl]). */
@Composable
fun ServerSelectRoute(navigator: Navigator, key: ServerSelect) {
    val presenter = rememberPresenter<ServerSelectPresenter>()
    val screen = rememberScreen(presenter, navigator = navigator, key = key)
    ServerSelectScreen(screen = screen)
}
