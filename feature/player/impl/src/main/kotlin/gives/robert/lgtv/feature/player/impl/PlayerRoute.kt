package gives.robert.lgtv.feature.player.impl

import androidx.compose.runtime.Composable
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberScreen

/** [key] says what to play; the presenter gets it as its key. */
@Composable
fun PlayerRoute(navigator: Navigator, key: Player) {
    val presenter = rememberPresenter<PlayerPresenter>()
    val screen = rememberScreen(presenter, navigator = navigator, key = key)
    PlayerScreen(screen = screen)
}
