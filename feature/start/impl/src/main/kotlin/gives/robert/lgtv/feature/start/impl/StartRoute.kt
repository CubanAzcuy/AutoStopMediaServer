package gives.robert.lgtv.feature.start.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

/** The start screen, driven by [StartPresenter], which moves on by itself once it decides where to go. */
@Composable
fun StartRoute(navigator: Navigator) {
    val presenter = rememberPresenter<StartPresenter>()
    val host = rememberPresenterHost(presenter, initial = StartState(), navigator = navigator)
    val state by host.state.collectAsState()
    StartScreen(state = state)
}
