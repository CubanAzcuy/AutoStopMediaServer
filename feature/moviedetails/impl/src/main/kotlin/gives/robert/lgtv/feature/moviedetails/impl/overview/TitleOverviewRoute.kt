package gives.robert.lgtv.feature.moviedetails.impl.overview

import androidx.compose.runtime.Composable
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.moviedetails.api.TitleOverview
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberScreen

/** [key] says which title; the presenter reads it with key<TitleOverview>(). */
@Composable
fun TitleOverviewRoute(navigator: Navigator, hazeState: HazeState, key: TitleOverview) {
    val presenter = rememberPresenter<TitleOverviewPresenter>()
    val screen = rememberScreen(presenter, navigator = navigator, key = key)
    TitleOverviewScreen(screen = screen, hazeState = hazeState)
}
