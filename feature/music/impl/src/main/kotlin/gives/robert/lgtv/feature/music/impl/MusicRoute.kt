package gives.robert.lgtv.feature.music.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

@Composable
fun MusicRoute(navigator: Navigator, hazeState: HazeState) {
    val presenter = rememberPresenter<MusicPresenter>()
    val host = rememberPresenterHost(presenter, initial = MusicState(), navigator = navigator)
    val state by host.state.collectAsState()

    MusicScreen(state = state, hazeState = hazeState)
}
