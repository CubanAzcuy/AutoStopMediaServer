package gives.robert.lgtv.feature.home.impl

import androidx.compose.runtime.Composable
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberScreen

@Composable
fun HomeRoute(navigator: Navigator, hazeState: HazeState) {
    val presenter = rememberPresenter<HomePresenter>()
    val screen = rememberScreen(presenter, navigator = navigator)

    HomeScreen(screen = screen, hazeState = hazeState)
}
