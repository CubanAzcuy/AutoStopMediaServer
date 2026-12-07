package gives.robert.lgtv.feature.player.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

/** [key] says what to play; the presenter reads it with key<Player>(). */
@Composable
fun PlayerRoute(navigator: Navigator, key: Player) {
    val presenter = rememberPresenter<PlayerPresenter>()
    val host = rememberPresenterHost(presenter, initial = PlayerState(), navigator = navigator, key = key)
    val state by host.state.collectAsState()
    PlayerScreen(state = state)
}
