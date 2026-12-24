package gives.robert.lgtv.feature.search.impl.gridsearch

import androidx.compose.runtime.Composable
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberScreen

@Composable
fun GridSearchRoute(navigator: Navigator, hazeState: HazeState) {
    val presenter = rememberPresenter<GridSearchPresenter>()
    val screen = rememberScreen(presenter, navigator = navigator)
    GridSearchScreen(screen = screen, hazeState = hazeState)
}
