package gives.robert.lgtv.feature.home.impl

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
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
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.feature.main.api.timeUpMessage
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.ui.ScreenError
import gives.robert.lgtv.ui.ScreenLoading
import gives.robert.lgtv.ui.glass.GlassButton
import gives.robert.lgtv.ui.glass.NoticeSheet
import gives.robert.lgtv.ui.glass.TimeUpPopup
import gives.robert.lgtv.ui.shelf.PosterGrid
import gives.robert.lgtv.ui.shelf.SpotlightRow
import gives.robert.lgtv.ui.shelf.StandardRow
import gives.robert.lgtv.ui.shelf.posterTileOf
import gives.robert.lgtv.ui.shelf.rememberInteractive

/**
 * Presentational only (a [Screen] in: its state to draw, its sink for events): the Home tab's content, under Main's bar. Main draws the background, the
 * tab bar and Settings, so this is just what goes below them: the spotlight row, then a row per shelf.
 */
@Composable
fun HomeScreen(screen: Screen<HomeState, SharedEvents>, hazeState: HazeState, modifier: Modifier = Modifier) {
    val state = screen.state
    val onMediaClick: (MediaItem) -> Unit = remember(screen.eventSink) { { media -> screen.eventSink(SharedEvents.MediaSelected(media)) } }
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
                remember(state.grid, onMediaClick) { state.grid.map { title -> posterTileOf(title.item, title.available) { onMediaClick(title.item) } } },
                header = { GlassButton(label = "Search", hazeState = hazeState, onClick = { screen.eventSink(HomeEvent.SearchClicked) }) },
            )
            state.opened -> HomeContent(state, onMediaClick, initialFocus, onInitialFocus = { hasRequestedFocus = true })
            loading != null -> ScreenLoading(loading, hazeState)
        }
        state.notice?.let { notice ->
            NoticeSheet(title = "Can't play this now", message = notice, okLabel = "OK", onOk = { screen.eventSink(HomeEvent.NoticeClosed) })
        }
        TimeUpPopup(state.timeUp?.timeUpMessage(), onOk = { screen.eventSink(HomeEvent.TimeUpOk) })
    }
}

/** The loaded tab: the spotlight row, then a row per shelf. */
@Composable
private fun HomeContent(state: HomeState, onMediaClick: (MediaItem) -> Unit, initialFocus: FocusRequester?, onInitialFocus: () -> Unit) {
    val shelves = remember(state.shelves) { state.shelves.toList() }
    LazyColumn(
        Modifier.fillMaxSize(),
        // Below the last row: room for its focus scale and border above the screen edge.
        contentPadding = PaddingValues(bottom = 48.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        if (state.spotlight.isNotEmpty()) {
            item(key = "spotlight", contentType = "spotlight") {
                SpotlightRow(rememberInteractive(state.spotlight, onMediaClick), initialFocus = initialFocus, onInitialFocus = onInitialFocus)
            }
        }
        items(shelves.size, key = { shelves[it].first.name }, contentType = { "shelf" }) { index ->
            StandardRow(shelves[index].first.name, rememberInteractive(shelves[index].second, onMediaClick))
        }
    }
}
