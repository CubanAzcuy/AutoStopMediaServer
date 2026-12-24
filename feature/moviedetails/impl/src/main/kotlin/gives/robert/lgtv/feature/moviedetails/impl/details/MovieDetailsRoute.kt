package gives.robert.lgtv.feature.moviedetails.impl.details

import androidx.compose.runtime.Composable
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberScreen

/** [key] says which movie (its id); the presenter reads it with key<MovieDetails>(). */
@Composable
fun MovieDetailsRoute(navigator: Navigator, hazeState: HazeState, key: MovieDetails) {
    val presenter = rememberPresenter<MovieDetailsPresenter>()
    val screen = rememberScreen(presenter, navigator = navigator, key = key)
    MovieDetailsScreen(screen = screen, hazeState = hazeState)
}
