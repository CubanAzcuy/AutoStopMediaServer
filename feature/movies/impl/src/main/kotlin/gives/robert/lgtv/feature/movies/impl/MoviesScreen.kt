package gives.robert.lgtv.feature.movies.impl

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.ui.ScreenError
import gives.robert.lgtv.ui.ScreenLoading
import gives.robert.lgtv.ui.shelf.VhsWall

/**
 * Presentational only (state in, no event sink): the Movies tab's content, under Main's bar. Every
 * movie as a VHS spine, shelf after shelf.
 */
@Composable
fun MoviesScreen(state: MoviesState, hazeState: HazeState, modifier: Modifier = Modifier) {
    val items = state.items
    val error = state.error
    val loading = state.loadingMessage
    Box(modifier.fillMaxSize()) {
        when {
            items != null -> VhsWall(items, state.letters, Modifier.fillMaxSize())
            error != null -> ScreenError("Couldn't load Movies: $error")
            loading != null -> ScreenLoading(loading, hazeState)
        }
    }
}
