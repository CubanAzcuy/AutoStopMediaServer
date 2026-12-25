package gives.robert.lgtv.feature.search.impl.search

import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation3.runtime.NavKey
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.ai.api.LanguageModel
import gives.robert.lgtv.ai.api.ModelStatus
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.feature.main.api.rememberWatchTime
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.feature.search.impl.refusalOf
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.StartedEffect
import gives.robert.lgtv.presenter.WhileSetEffect
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.session.SearchQuery
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.message
import kotlin.math.roundToInt
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.filterNotNull

/**
 * Searches the server as the user types (after a short pause), or when they press search. What
 * they say into the mic is a description, not a title: the [LanguageModel] (Gemini, or the model
 * on the box) names its likeliest titles first, and the server is searched for each. Without a
 * model to ask (the box's not downloaded yet), the spoken words are searched as they are.
 */
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(SearchPresenter::class)
@Inject
class SearchPresenter(
    private val query: SearchQuery,
    private val model: LanguageModel,
    private val findTitles: FindTitles,
    /** A timed sub account's time: only what fits can play. */
    private val clock: WatchClock,
) : Presenter<SharedEvents, SearchState> {

    companion object {
        /** How long typing has to pause before it searches. */
        private const val TYPING_PAUSE_MS = 400L
    }

    @OptIn(FlowPreview::class)
    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<SearchState, SharedEvents> {
        var phase by rememberRetained { mutableStateOf<SearchPhase>(SearchPhase.Nothing) }
        // Being searched for now; one cut off by leaving the tab carries on when it's back.
        var request by rememberRetained { mutableStateOf<SearchRequest?>(null) }
        // The last press of search taken, so coming back to the tab doesn't take it again.
        var lastPress by rememberRetained { mutableIntStateOf(0) }
        val modelStatus by model.status.collectAsStateWithLifecycle()
        val watchTime = rememberWatchTime(clock, navigator)
        // Why OK on a card didn't play it.
        var notice by remember { mutableStateOf<String?>(null) }
        // The player's been asked for and the tab hasn't been back since: another OK doesn't open a second one.
        var playerAsked by remember { mutableStateOf(false) }
        StartedEffect { playerAsked = false }

        StartedEffect {
            query.text.debounce(TYPING_PAUSE_MS).collect { text ->
                // Spoken text goes through the model (below), not straight to the server.
                if (text.isNotBlank() && text != phase.heard && text != (phase as? SearchPhase.Found)?.words) request = SearchRequest.Typed(text)
            }
        }
        StartedEffect {
            query.submitted.filterNotNull().filter { press -> press.number != lastPress }.collect { press ->
                lastPress = press.number
                when {
                    press.spoken -> request = SearchRequest.Spoken(press.text)
                    // Already searched while typing: its results are on screen.
                    (phase as? SearchPhase.Found)?.words == press.text -> Unit
                    else -> request = SearchRequest.Pressed(press.text)
                }
            }
        }
        WhileSetEffect(request) { asked ->
            findTitles(asked).collect { next -> phase = next }
            request = null
        }
        // The model just arrived: the spoken search that waited for it goes through it now.
        SideEffect(modelStatus, phase) {
            if (modelStatus == ModelStatus.Downloaded && phase.askModelLater) phase.heard?.let { heard -> request = SearchRequest.Spoken(heard) }
        }

        val eventSink = rememberEventSink<SharedEvents> { event ->
            when (event) {
                is SharedEvents.MediaSelected -> {
                    val destination = destinationOf(event.media)
                    when {
                        destination !is Player -> navigator.push(destination)
                        !playerAsked -> {
                            notice = clock.refusalOf(event.media)
                            if (notice == null) {
                                playerAsked = true
                                navigator.push(destination)
                            }
                        }
                        else -> Unit
                    }
                }
                SearchEvent.NoticeClosed -> notice = null
                SearchEvent.TimeUpOk -> watchTime.confirmTimeUp()
            }
        }

        val found = phase as? SearchPhase.Found
        return Screen(
            SearchState(
                working = workingTextOf(phase),
                error = (phase as? SearchPhase.Failed)?.message,
                results = remember(found) { found?.let(::resultsOf) },
                modelNote = modelNoteOf(modelStatus),
                notice = notice,
                timeUp = watchTime.timeUp,
            ),
            eventSink,
        )
    }

    /** A movie or show opens its page; an episode (or another video) plays. */
    private fun destinationOf(media: MediaItem): NavKey = when (media.type) {
        ItemType.MOVIE, ItemType.SERIES -> MovieDetails(media.id)
        ItemType.EPISODE, ItemType.VIDEO ->
            Player(media.id, versionId = null, audioId = null, subtitleId = null, startMs = media.userData.resumePosition?.inWholeMilliseconds ?: 0)
    }

    private fun resultsOf(found: SearchPhase.Found) = SearchResults(
        heading = found.words?.let { words -> "Results for $words" } ?: "Best matches",
        heard = found.heard?.let { spoken -> "You said: “$spoken”" },
        guesses = found.guesses.takeIf { it.isNotEmpty() }?.joinToString(prefix = "Looked for: ", separator = " · "),
        nothingFound = "Nothing found for ${found.heard ?: found.words}",
        items = found.items,
    )

    /** What the working view says: thinking about what was said, or searching for a title. */
    private fun workingTextOf(phase: SearchPhase): String? = when (phase) {
        is SearchPhase.Thinking -> "Working out what you meant…"
        is SearchPhase.Searching -> "Searching for “${phase.words}”…"
        else -> null
    }

    /** A line about the model when it's not simply ready: downloading, or failed. */
    private fun modelNoteOf(status: ModelStatus): String? = when (status) {
        is ModelStatus.Downloading ->
            "Getting ${model.displayName} ready for spoken searches: ${(status.fraction * 100).roundToInt()}%"
        is ModelStatus.Failed -> "Spoken searches use your words as they are (${status.reason})"
        else -> null
    }
}
