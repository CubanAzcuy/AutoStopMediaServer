package gives.robert.lgtv.feature.home.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

@Composable
fun HomeRoute(navigator: Navigator, hazeState: HazeState) {
    val presenter = rememberPresenter<HomePresenter>()
    val host = rememberPresenterHost(presenter, initial = HomeState(), navigator = navigator)
    val state by host.state.collectAsState()

    HomeScreen(state = state, hazeState = hazeState)
}
