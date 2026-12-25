package gives.robert.lgtv.feature.home.impl

import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.Composable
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
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.feature.main.api.rememberWatchTime
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.feature.moviedetails.api.TitleOverview
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.feature.search.api.GridSearch
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.StartedEffect
import gives.robert.lgtv.presenter.StartedOnceEffect
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.sdk.session.isGrid
import gives.robert.lgtv.sdk.session.isSimpleApp
import gives.robert.lgtv.ui.boardAccent
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.ui.rememberLoadingMessage
import gives.robert.lgtv.ui.shelf.lengthLeft
import kotlinx.coroutines.CoroutineScope

// Session-scoped: made from the signed-in user's graph, so it can inject the LibraryRepository.
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(HomePresenter::class)
@Inject
class HomePresenter(
    /** Who's signed in, where. */
    private val active: AccountSession,
    private val loadHomeFeed: LoadHomeFeed,
    private val phrases: LoadingPhrases,
    /** A timed sub account's time: Home shows what can play now, and ends it when nothing fits. */
    private val clock: WatchClock,
) : Presenter<SharedEvents, HomeState> {

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<HomeState, SharedEvents> {
        var feed by rememberRetained { mutableStateOf<HomeFeed?>(null) }
        var error by rememberRetained { mutableStateOf<String?>(null) }
        // Why OK on a title didn't play it.
        var notice by remember { mutableStateOf<String?>(null) }
        // The player's been asked for and Home hasn't been back since: another OK doesn't open a second one.
        var playerAsked by remember { mutableStateOf(false) }
        StartedEffect { playerAsked = false }
        val watchTime = rememberWatchTime(clock, navigator)

        // The grid (what was watched is swapped) and a timed account (what fits has changed) load
        // every time Home is shown; everyone else once, so coming back keeps what it loaded.
        val everyTime = active.isGrid || watchTime.timed
        HomeEffect(everyTime) {
            when (val loaded = loadHomeFeed(feed)) {
                // A failed reload leaves what's on screen.
                is ApiResult.Error -> if (feed == null) error = loaded.type.message
                is ApiResult.Content -> {
                    feed = loaded.value
                    error = null
                    // Nothing can play in the time left: it's as good as up.
                    if (watchTime.timed && loaded.value.isEmpty) clock.nothingFits()
                }
            }
        }

        val eventSink = rememberEventSink<SharedEvents> { event ->
            when (event) {
                is SharedEvents.MediaSelected -> {
                    val destination = destinationOf(event.media)
                    when {
                        destination !is Player -> navigator.push(destination)
                        // A faded poster says why instead of playing.
                        !clock.fitsNow(event.media) -> notice = cantPlayNote(event.media)
                        !playerAsked -> {
                            playerAsked = true
                            navigator.push(destination)
                        }
                        else -> Unit
                    }
                }
                HomeEvent.NoticeClosed -> notice = null
                HomeEvent.SearchClicked -> navigator.push(GridSearch)
                HomeEvent.TimeUpOk -> watchTime.confirmTimeUp()
            }
        }

        val shown = feed
        val opened = shown != null || error != null
        return Screen(
            HomeState(
                opened = opened,
                loadingMessage = rememberLoadingMessage(phrases, Destination.Home, active.kind.boardAccent(), loading = !opened),
                shelves = (shown as? HomeFeed.Rows)?.shelves.orEmpty(),
                spotlight = (shown as? HomeFeed.Rows)?.spotlight.orEmpty(),
                // What fits changes with the time left.
                grid = remember(shown, watchTime.minutesLeft) {
                    (shown as? HomeFeed.Grid)?.items?.map { item -> GridTitle(item, available = clock.fitsNow(item)) }
                },
                error = error,
                notice = notice,
                timeUp = watchTime.timeUp,
            ),
            eventSink,
        )
    }

    /** Runs [load] each time Home is shown ([everyTime]), or just the first time. */
    @Composable
    private fun HomeEffect(everyTime: Boolean, load: suspend CoroutineScope.() -> Unit) {
        if (everyTime) StartedEffect(block = load) else StartedOnceEffect(block = load)
    }

    /**
     * Where OK on [media] goes: a movie or show to its details page; an episode (or another video)
     * plays from where it stopped, as in Search. The grid plays everything; the simple look opens
     * everything's overview (episodes too).
     */
    private fun destinationOf(media: MediaItem): NavKey = when {
        active.isGrid -> playerFor(media)
        active.isSimpleApp -> TitleOverview(media.id)
        media.type == ItemType.MOVIE || media.type == ItemType.SERIES -> MovieDetails(media.id)
        else -> playerFor(media)
    }

    /** Why [item] can't play in the time left. */
    private fun cantPlayNote(item: MediaItem): String =
        if (item.lengthLeft() == null) "Length unknown: can't play on a timed account" else "Not enough time left for this one"

    /** [item] in the player, from where it stopped, with the account's picks. */
    private fun playerFor(item: MediaItem) =
        Player(item.id, versionId = null, audioId = null, subtitleId = null, startMs = item.userData.resumePosition?.inWholeMilliseconds ?: 0)
}
