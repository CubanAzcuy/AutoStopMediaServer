package gives.robert.lgtv.feature.search.impl.gridsearch

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

@Composable
fun GridSearchRoute(navigator: Navigator, hazeState: HazeState) {
    val presenter = rememberPresenter<GridSearchPresenter>()
    val host = rememberPresenterHost(presenter, initial = GridSearchState(), navigator = navigator)
    val state by host.state.collectAsState()
    GridSearchScreen(state = state, hazeState = hazeState)
}
