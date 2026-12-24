package gives.robert.lgtv.feature.shows.impl

import androidx.compose.runtime.Composable
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberScreen

@Composable
fun ShowsRoute(navigator: Navigator, hazeState: HazeState) {
    val presenter = rememberPresenter<ShowsPresenter>()
    val screen = rememberScreen(presenter, navigator = navigator)

    ShowsScreen(screen = screen, hazeState = hazeState)
}
