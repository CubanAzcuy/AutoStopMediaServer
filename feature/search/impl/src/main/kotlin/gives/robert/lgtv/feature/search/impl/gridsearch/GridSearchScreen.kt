package gives.robert.lgtv.feature.search.impl.gridsearch

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.main.api.timeUpMessage
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.ui.glass.GlassSearchField
import gives.robert.lgtv.ui.glass.NoticeSheet
import gives.robert.lgtv.ui.glass.TimeUpPopup
import gives.robert.lgtv.ui.glass.onBackgroundColor
import gives.robert.lgtv.ui.glass.rememberVoiceInput
import gives.robert.lgtv.ui.shelf.PosterGrid
import gives.robert.lgtv.ui.shelf.posterTileOf

/**
 * Presentational only: the grid look's search. The field at the top (open, with its mic), then
 * what matches as the same posters as Home, or a line saying why there are none. Focus stays in
 * the field while results come in; DOWN reaches them.
 */
@Composable
fun GridSearchScreen(screen: Screen<GridSearchState, GridSearchEvent>, hazeState: HazeState, modifier: Modifier = Modifier) {
    val state = screen.state
    val onQueryChange: (String) -> Unit = { query -> screen.eventSink(GridSearchEvent.QueryChanged(query)) }
    val voice = rememberVoiceInput(onPartial = onQueryChange, onResult = onQueryChange)
    Column(modifier.fillMaxSize().padding(top = 32.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        GlassSearchField(
            hazeState = hazeState,
            query = state.query,
            onQueryChange = onQueryChange,
            onSubmit = onQueryChange,
            startExpanded = true,
            listening = voice.isListening,
            onVoiceClick = { if (voice.isListening) voice.stop() else voice.start() },
            modifier = Modifier.align(Alignment.CenterHorizontally),
        )
        val results = state.results
        val message = state.message
        when {
            message != null -> Box(Modifier.fillMaxWidth().padding(top = 48.dp), contentAlignment = Alignment.TopCenter) {
                Text(message, style = MaterialTheme.typography.titleMedium, color = onBackgroundColor())
            }
            results != null -> PosterGrid(
                remember(results, screen.eventSink) { results.map { item -> posterTileOf(item, available = true) { screen.eventSink(GridSearchEvent.Play(item)) } } },
                focusFirst = false,
            )
        }
    }
    state.notice?.let { notice ->
        NoticeSheet(title = "Can't play this now", message = notice, okLabel = "OK", onOk = { screen.eventSink(GridSearchEvent.NoticeClosed) })
    }
    TimeUpPopup(state.timeUp?.timeUpMessage(), onOk = { screen.eventSink(GridSearchEvent.TimeUpOk) })
}
