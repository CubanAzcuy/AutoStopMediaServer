package gives.robert.lgtv.feature.movies.impl

import androidx.compose.runtime.Composable
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberScreen

@Composable
fun MoviesRoute(navigator: Navigator, hazeState: HazeState) {
    val presenter = rememberPresenter<MoviesPresenter>()
    val screen = rememberScreen(presenter, navigator = navigator)

    MoviesScreen(screen = screen, hazeState = hazeState)
}
