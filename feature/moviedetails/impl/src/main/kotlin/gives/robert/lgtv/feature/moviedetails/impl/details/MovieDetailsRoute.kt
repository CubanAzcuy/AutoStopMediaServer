package gives.robert.lgtv.feature.moviedetails.impl.details

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

/** [key] says which movie (its id); the presenter reads it with key<MovieDetails>(). */
@Composable
fun MovieDetailsRoute(navigator: Navigator, hazeState: HazeState, key: MovieDetails) {
    val presenter = rememberPresenter<MovieDetailsPresenter>()
    val host = rememberPresenterHost(presenter, initial = MovieDetailsState(), navigator = navigator, key = key)
    val state by host.state.collectAsState()
    MovieDetailsScreen(state = state, hazeState = hazeState)
}
