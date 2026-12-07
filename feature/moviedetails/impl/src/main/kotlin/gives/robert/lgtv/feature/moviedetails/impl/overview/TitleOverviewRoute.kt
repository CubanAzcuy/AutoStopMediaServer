package gives.robert.lgtv.feature.moviedetails.impl.overview

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.moviedetails.api.TitleOverview
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

/** [key] says which title; the presenter reads it with key<TitleOverview>(). */
@Composable
fun TitleOverviewRoute(navigator: Navigator, hazeState: HazeState, key: TitleOverview) {
    val presenter = rememberPresenter<TitleOverviewPresenter>()
    val host = rememberPresenterHost(presenter, initial = TitleOverviewState(), navigator = navigator, key = key)
    val state by host.state.collectAsState()
    TitleOverviewScreen(state = state, hazeState = hazeState)
}
