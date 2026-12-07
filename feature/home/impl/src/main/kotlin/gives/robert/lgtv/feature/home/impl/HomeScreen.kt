package gives.robert.lgtv.feature.home.impl

import gives.robert.lgtv.ui.glass.TimeUpPopup
import gives.robert.lgtv.ui.shelf.PosterGrid
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.unit.dp
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.ui.ScreenError
import gives.robert.lgtv.ui.glass.GlassButton
import gives.robert.lgtv.ui.ScreenLoading
import gives.robert.lgtv.ui.shelf.SpotlightRow
import gives.robert.lgtv.ui.shelf.StandardRow

/**
 * Presentational only (state in, no event sink: any action is a callback the presenter puts in
 * the state): the Home tab's content, under Main's bar. Main draws the background, the
 * tab bar and Settings, so this is just what goes below them: the spotlight row, then a row per shelf.
 */
@Composable
fun HomeScreen(state: HomeState, hazeState: HazeState, modifier: Modifier = Modifier) {
    // The centre spotlight card takes focus when it first appears (it asks for it itself, see
    // SpotlightCard), the first time only: coming back to Home keeps wherever focus was
    // (hasRequestedFocus is saved with the screen). After that, no card is asked to take focus.
    val focusRequester = remember { FocusRequester() }
    var hasRequestedFocus by rememberSaveable { mutableStateOf(false) }
    val initialFocus = focusRequester.takeIf { !hasRequestedFocus }

    Box(modifier.fillMaxSize()) {
        val error = state.error
        val loading = state.loadingMessage
        when {
            error != null -> ScreenError("Couldn't load Home: $error")
            state.grid != null -> PosterGrid(
                state.grid,
                header = state.onSearch?.let { onSearch -> { GlassButton(label = "Search", hazeState = hazeState, onClick = onSearch) } },
            )
            state.opened -> HomeContent(state, initialFocus, onInitialFocus = { hasRequestedFocus = true })
            loading != null -> ScreenLoading(loading, hazeState)
        }
        TimeUpPopup(state.timeUp)
    }
}

/** The loaded tab: the spotlight row, then a row per shelf. */
@Composable
private fun HomeContent(state: HomeState, initialFocus: FocusRequester?, onInitialFocus: () -> Unit) {
    val shelves = remember(state.shelves) { state.shelves.toList() }
    LazyColumn(
        Modifier.fillMaxSize(),
        // Below the last row: room for its focus scale and border above the screen edge.
        contentPadding = PaddingValues(bottom = 48.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        if (state.spotlight.isNotEmpty()) {
            item(key = "spotlight", contentType = "spotlight") {
                SpotlightRow(state.spotlight, initialFocus = initialFocus, onInitialFocus = onInitialFocus)
            }
        }
        items(shelves.size, key = { shelves[it].first.name }, contentType = { "shelf" }) { index ->
            StandardRow(shelves[index].first.name, shelves[index].second)
        }
    }
}
