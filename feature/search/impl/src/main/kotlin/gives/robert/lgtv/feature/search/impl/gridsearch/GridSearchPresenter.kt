package gives.robert.lgtv.feature.search.impl.gridsearch

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.navigation3.runtime.NavKey
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.feature.main.api.rememberWatchTime
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.feature.search.impl.refusalOf
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.message
import kotlin.time.Duration.Companion.milliseconds
import kotlinx.coroutines.delay

/**
 * The grid look's search: as you type (after a short pause), what matches, as posters: movies and
 * episodes as they are, a show as its episodes (so OK always plays). Only what can play now (the
 * age limit and, timed, the time left, as everywhere). OK plays it in place of this screen, so
 * when it's done (or Back) it's the grid again.
 */
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(GridSearchPresenter::class)
@Inject
class GridSearchPresenter(
    private val searchPlayableTitles: SearchPlayableTitles,
    private val clock: WatchClock,
) : Presenter<GridSearchEvent, GridSearchState> {

    companion object {
        /** Typing pauses this long before it searches. */
        private val PAUSE = 400.milliseconds

        /** Shortest search. */
        private const val MIN_LENGTH = 2
    }

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<GridSearchState, GridSearchEvent> {
        var query by rememberRetained { mutableStateOf("") }
        // What the last search found, and for what (coming back doesn't search the same again).
        var searched by rememberRetained { mutableStateOf<String?>(null) }
        var found by rememberRetained { mutableStateOf<ApiResult<List<MediaItem>>?>(null) }
        var searching by remember { mutableStateOf(false) }
        // Why OK on a tile didn't play it.
        var notice by remember { mutableStateOf<String?>(null) }
        // This screen is on its way out to the player: another OK must not go back again.
        var playerAsked by remember { mutableStateOf(false) }
        val watchTime = rememberWatchTime(clock, navigator)

        // Starts over whenever the words change, so an older search never answers for newer words.
        val words = query.trim()
        LaunchedEffect(words) {
            searching = false
            if (words == searched) return@LaunchedEffect
            if (words.length < MIN_LENGTH) {
                searched = null
                found = null
                return@LaunchedEffect
            }
            delay(PAUSE)
            searching = true
            found = searchPlayableTitles(words)
            searched = words
            searching = false
        }

        val eventSink = rememberEventSink<GridSearchEvent> { event ->
            when (event) {
                GridSearchEvent.TimeUpOk -> watchTime.confirmTimeUp()
                is GridSearchEvent.QueryChanged -> query = event.query
                // In place of this screen (from where it stopped): done or Back, it's the grid.
                is GridSearchEvent.Play -> if (!playerAsked) {
                    // The time left has gone down since this was found.
                    notice = clock.refusalOf(event.item)
                    if (notice == null) {
                        playerAsked = true
                        navigator.back()
                        navigator.push(
                            Player(event.item.id, versionId = null, audioId = null, subtitleId = null, startMs = event.item.userData.resumePosition?.inWholeMilliseconds ?: 0),
                        )
                    } else Unit
                } else Unit
                GridSearchEvent.NoticeClosed -> notice = null
            }
        }

        val results = (found as? ApiResult.Content)?.value
        val error = (found as? ApiResult.Error)?.type?.message
        return Screen(
            GridSearchState(
                query = query,
                results = results,
                message = when {
                    searching && results == null -> "Looking…"
                    error != null -> "Couldn't search: $error"
                    results == null -> "Type a name: a film, a show, an episode"
                    results.isEmpty() -> "Nothing called that"
                    else -> null
                },
                notice = notice,
                timeUp = watchTime.timeUp,
            ),
            eventSink,
        )
    }
}
