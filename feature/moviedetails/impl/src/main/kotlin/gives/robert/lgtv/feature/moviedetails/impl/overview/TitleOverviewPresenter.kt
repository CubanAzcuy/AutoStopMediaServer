package gives.robert.lgtv.feature.moviedetails.impl.overview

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
import gives.robert.lgtv.commonsense.api.CommonSenseRatings
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.data.library.api.picksFor
import gives.robert.lgtv.feature.main.api.rememberWatchTime
import gives.robert.lgtv.feature.moviedetails.api.TitleOverview
import gives.robert.lgtv.feature.moviedetails.impl.details.DetailsAction
import gives.robert.lgtv.feature.moviedetails.impl.details.DetailsButton
import gives.robert.lgtv.feature.moviedetails.impl.details.favoriteButton
import gives.robert.lgtv.feature.moviedetails.impl.details.itemInfoOf
import gives.robert.lgtv.feature.moviedetails.impl.details.rememberAgeRating
import gives.robert.lgtv.feature.moviedetails.impl.doesntFitNote
import gives.robert.lgtv.feature.moviedetails.impl.lengthFrom
import gives.robert.lgtv.feature.moviedetails.impl.rewindRefusal
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.StartedEffect
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.presenter.rememberRetainedScope
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.boardAccent
import gives.robert.lgtv.ui.format.clock
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.ui.rememberLoadingMessage
import kotlin.time.Duration
import kotlinx.coroutines.launch

/**
 * An age-limited sub account's overview of a title: what it is, its age, and play. A show plays
 * the next episode to watch (the one part-way through, else the first not watched). Everything
 * comes through the account's library (its age limit, its own watching and favourites).
 */
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(TitleOverviewPresenter::class)
@Inject
class TitleOverviewPresenter(
    private val active: AccountSession,
    private val library: LibraryRepository,
    private val loadOverview: LoadOverview,
    private val commonSense: CommonSenseRatings,
    private val phrases: LoadingPhrases,
    /** A timed sub account's time: only what fits can play. */
    private val clock: WatchClock,
) : Presenter<TitleOverviewEvent, TitleOverviewState> {

    /**
     * The title, why it couldn't be loaded the last time (the one shown before stays), and why
     * the last OK on Play didn't play it ([notice]).
     */
    private data class Kept(val title: OverviewTitle? = null, val error: String? = null, val notice: String? = null)

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<TitleOverviewState, TitleOverviewEvent> {
        val itemId = (key as TitleOverview).itemId
        var kept by rememberRetained { mutableStateOf(Kept()) }
        var overviewOpen by rememberRetained { mutableStateOf(false) }
        val rating = rememberAgeRating(commonSense, itemId)
        val time = rememberWatchTime(clock, navigator)
        val scope = rememberRetainedScope()
        // The player's been asked for and this hasn't been back since: another OK doesn't open a second one.
        var playerAsked by remember { mutableStateOf(false) }

        // Each time it's shown: coming back from the player, where it stopped changed.
        StartedEffect(itemId) {
            playerAsked = false
            when (val loaded = loadOverview(itemId)) {
                is ApiResult.Error -> kept = kept.copy(error = loaded.type.message)
                is ApiResult.Content -> kept = Kept(title = loaded.value)
            }
        }

        val eventSink = rememberEventSink<TitleOverviewEvent> { event ->
            when (event) {
                is TitleOverviewEvent.ButtonClicked -> kept.title?.let { shown ->
                    when (event.action) {
                        // From where it stopped, or the start (not once rewind is off); only what fits the time left.
                        DetailsAction.Play, DetailsAction.Restart -> if (!playerAsked) {
                            val target = shown.toPlay
                            val resume = target.userData.resumePosition
                            val from = resume.takeIf { event.action == DetailsAction.Play }
                            val length = target.lengthFrom(from)
                            val rewindOff = rewindRefusal(clock.session.value, from?.inWholeMilliseconds ?: 0, resume)
                            if (rewindOff != null) {
                                kept = kept.copy(notice = rewindOff)
                            } else if (clock.fits(length ?: Duration.INFINITE)) {
                                playerAsked = true
                                kept = kept.copy(notice = null)
                                scope.launch { navigator.push(playerFor(target, from)) }
                            } else {
                                kept = kept.copy(notice = doesntFitNote(length, time.minutesLeft))
                            }
                        } else Unit
                        DetailsAction.Favorite -> {
                            val favorite = !shown.item.userData.isFavorite
                            scope.launch {
                                library.setFavorite(shown.item.id, favorite)
                                kept = kept.copy(title = kept.title?.withFavorite(favorite))
                            }
                        }
                        DetailsAction.Trailer, DetailsAction.Watched, DetailsAction.MediaInfo -> Unit // not offered here
                    }
                }
                is TitleOverviewEvent.OverviewShown -> overviewOpen = event.open
                TitleOverviewEvent.TimeUpOk -> time.confirmTimeUp()
            }
        }

        val (shown, error) = kept
        return Screen(
            TitleOverviewState(
                loadingMessage = rememberLoadingMessage(phrases, Destination.Details, active.kind.boardAccent(), loading = shown == null && error == null),
                error = error,
                info = remember(shown) { shown?.let { itemInfoOf(it.item) } },
                review = rating.review,
                ownAge = rating.ownAge,
                buttons = remember(shown) { shown?.let(::buttonsOf).orEmpty() },
                timeNote = kept.notice ?: time.minutesLeft?.let { left -> timeNoteOf(shown, left) },
                overviewOpen = overviewOpen,
                timeUp = time.timeUp,
            ),
            eventSink,
        )
    }

    /** The player for [target], with the account's picks for it. */
    private suspend fun playerFor(target: MediaItem, from: Duration?): Player {
        val picks = library.choice(target.id).picksFor(target.versions)
        return Player(target.id, picks.versionId, picks.audioId, picks.subtitleId, startMs = from?.inWholeMilliseconds ?: 0, fromDetails = true)
    }

    private fun OverviewTitle.withFavorite(favorite: Boolean) = copy(item = item.copy(userData = item.userData.copy(isFavorite = favorite)))

    /** Play (or Resume, or a show's next episode), Restart when part-way, and Favourite. */
    private fun buttonsOf(title: OverviewTitle): List<DetailsButton> {
        val resume = title.toPlay.userData.resumePosition
        val playLabel = title.nextEpisode?.label()?.let { "Play $it" } ?: "Play"
        return listOfNotNull(
            if (resume != null) DetailsButton(DetailsAction.Play, "Resume from ${resume.clock()}")
            else DetailsButton(DetailsAction.Play, playLabel).takeIf { title.item.type != ItemType.SERIES || title.nextEpisode != null },
            DetailsButton(DetailsAction.Restart, "Start over").takeIf { resume != null },
            favoriteButton(title.item),
        )
    }

    /** A timed account's line under the buttons: the time left, or why Play won't play. */
    private fun timeNoteOf(shown: OverviewTitle?, minutesLeft: Int): String {
        // A show with no episode to play has nothing to measure.
        val target = shown?.toPlay?.takeIf { it.type != ItemType.SERIES } ?: return "$minutesLeft min left"
        val length = target.lengthFrom(target.userData.resumePosition)
        return if (length != null && clock.fits(length)) "$minutesLeft min left" else doesntFitNote(length, minutesLeft)
    }

    /** "S1 · E3"; null when the server didn't number it. */
    private fun MediaItem.label(): String? {
        val season = seasonNumber ?: return episodeNumber?.let { "E$it" }
        val number = episodeNumber ?: return null
        return "S$season · E$number"
    }
}
