package gives.robert.lgtv.feature.search.impl.search

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

@Composable
fun SearchRoute(navigator: Navigator, hazeState: HazeState) {
    val presenter = rememberPresenter<SearchPresenter>()
    val host = rememberPresenterHost(presenter, initial = SearchState(), navigator = navigator)
    val state by host.state.collectAsState()

    SearchScreen(state = state, hazeState = hazeState)
}
