package gives.robert.lgtv.feature.start.impl

import androidx.compose.runtime.Composable
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberScreen

/** The start screen, driven by [StartPresenter], which moves on by itself once it decides where to go. */
@Composable
fun StartRoute(navigator: Navigator) {
    val presenter = rememberPresenter<StartPresenter>()
    val screen = rememberScreen(presenter, navigator = navigator)
    StartScreen(screen = screen)
}
