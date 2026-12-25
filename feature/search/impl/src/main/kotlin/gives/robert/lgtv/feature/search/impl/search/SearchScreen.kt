package gives.robert.lgtv.feature.search.impl.search

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.feature.main.api.timeUpMessage
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.ui.ScreenError
import gives.robert.lgtv.ui.glass.NoticeSheet
import gives.robert.lgtv.ui.glass.OnBackgroundText
import gives.robert.lgtv.ui.glass.TimeUpPopup
import gives.robert.lgtv.ui.glass.rememberOnBackgroundColor
import gives.robert.lgtv.ui.shelf.MediaShelf
import gives.robert.lgtv.ui.shelf.rememberInteractive

/** The gap at the screen's edges. */
private val Edge = 48.dp

/**
 * Presentational only (a [Screen] in: its state to draw, its sink for events): the Search tab under Main's bar. Results as a row of
 * cards, the board while it works, or a hint before anything's been asked.
 */
@Composable
fun SearchScreen(screen: Screen<SearchState, SharedEvents>, hazeState: HazeState, modifier: Modifier = Modifier) {
    val state = screen.state
    val working = state.working
    val results = state.results
    val error = state.error
    Box(modifier.fillMaxSize()) {
        when {
            working != null -> SearchWorking(working, Modifier.padding(start = Edge, top = 24.dp))
            results != null -> Results(results) { media -> screen.eventSink(SharedEvents.MediaSelected(media)) }
            error != null -> ScreenError("Couldn't search: $error")
            else -> Hint()
        }
        state.modelNote?.let { note -> ModelNote(note) }
        state.notice?.let { notice ->
            NoticeSheet(title = "Can't play this now", message = notice, okLabel = "OK", onOk = { screen.eventSink(SearchEvent.NoticeClosed) })
        }
        TimeUpPopup(state.timeUp?.timeUpMessage(), onOk = { screen.eventSink(SearchEvent.TimeUpOk) })
    }
}

/** What was said (if spoken), then what was searched and the cards. */
@Composable
private fun Results(results: SearchResults, onMediaClick: (MediaItem) -> Unit) {
    Column(Modifier.padding(top = 16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        results.heard?.let { heard -> Secondary(heard, Modifier.padding(horizontal = Edge)) }
        results.guesses?.let { guesses -> Secondary(guesses, Modifier.padding(horizontal = Edge)) }
        if (results.items.isEmpty()) {
            Secondary(results.nothingFound, Modifier.padding(horizontal = Edge))
        } else {
            // A few results wrap onto lines; a lot make a row.
            MediaShelf(results.heading, rememberInteractive(results.items, onMediaClick))
        }
    }
}

@Composable
private fun BoxScope.Hint() {
    Secondary(
        "Type a title, or press the mic and describe a movie or show",
        Modifier.align(Alignment.Center),
    )
}

/** The model's progress, small, at the bottom left. */
@Composable
private fun BoxScope.ModelNote(note: String) {
    Secondary(note, Modifier.align(Alignment.BottomStart).padding(Edge))
}

@Composable
private fun Secondary(text: String, modifier: Modifier = Modifier) {
    OnBackgroundText(text, rememberOnBackgroundColor(), MaterialTheme.typography.bodyLarge, modifier, alpha = 0.8f)
}
