package gives.robert.lgtv.feature.music.impl

import androidx.compose.runtime.Composable
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberScreen

@Composable
fun MusicRoute(navigator: Navigator, hazeState: HazeState) {
    val presenter = rememberPresenter<MusicPresenter>()
    val screen = rememberScreen(presenter, navigator = navigator)

    MusicScreen(screen = screen, hazeState = hazeState)
}
