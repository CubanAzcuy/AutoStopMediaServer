package gives.robert.lgtv.feature.search.impl.search

import androidx.compose.runtime.Composable
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberScreen

@Composable
fun SearchRoute(navigator: Navigator, hazeState: HazeState) {
    val presenter = rememberPresenter<SearchPresenter>()
    val screen = rememberScreen(presenter, navigator = navigator)

    SearchScreen(screen = screen, hazeState = hazeState)
}
