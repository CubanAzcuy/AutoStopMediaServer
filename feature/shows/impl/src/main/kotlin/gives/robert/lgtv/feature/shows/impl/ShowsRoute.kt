package gives.robert.lgtv.feature.shows.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

@Composable
fun ShowsRoute(navigator: Navigator, hazeState: HazeState) {
    val presenter = rememberPresenter<ShowsPresenter>()
    val host = rememberPresenterHost(presenter, initial = ShowsState(), navigator = navigator)
    val state by host.state.collectAsState()

    ShowsScreen(state = state, hazeState = hazeState)
}
