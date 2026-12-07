package gives.robert.lgtv.feature.movies.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

@Composable
fun MoviesRoute(navigator: Navigator, hazeState: HazeState) {
    val presenter = rememberPresenter<MoviesPresenter>()
    val host = rememberPresenterHost(presenter, initial = MoviesState(), navigator = navigator)
    val state by host.state.collectAsState()

    MoviesScreen(state = state, hazeState = hazeState)
}
