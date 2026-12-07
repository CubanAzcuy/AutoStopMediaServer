package gives.robert.lgtv.feature.moviedetails.impl.overview

import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.feature.accounts.api.Accounts
import gives.robert.lgtv.feature.main.api.timeUpEnding
import gives.robert.lgtv.feature.main.api.timeUpMessage
import gives.robert.lgtv.ui.glass.TimeUpNotice
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.commonsense.api.CommonSenseRatings
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.api.picksFor
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.data.library.api.WatchSession
import gives.robert.lgtv.feature.moviedetails.api.TitleOverview
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.R
import gives.robert.lgtv.ui.boardAccent
import gives.robert.lgtv.ui.format.clock
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.ui.shelf.CardFacts
import gives.robert.lgtv.ui.shelf.FactsStyle
import kotlin.time.Duration
import gives.robert.lgtv.feature.moviedetails.impl.details.DetailsButton
import gives.robert.lgtv.feature.moviedetails.impl.details.MovieItemInfo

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
    private val commonSense: CommonSenseRatings,
    private val phrases: LoadingPhrases,
    /** A timed sub account's time: only what fits can play. */
    private val clock: WatchClock,
) : StatefulPresenter<TitleOverviewEvent, TitleOverviewState, TitleOverviewPresenter.Internal>(Internal()) {

    data class Internal(
        val loading: Boolean = true,
        val error: String? = null,
        val item: MediaItem? = null,
        /** A show's next episode to play; null for a movie or an episode. */
        val nextEpisode: MediaItem? = null,
        val review: CommonSenseReview? = null,
        val ownAge: Int? = null,
        val overviewOpen: Boolean = false,
        /** A timed account's minutes left; null: not timed. */
        val minutesLeft: Int? = null,
        /** Why a timed account's time is up; null while it isn't. */
        val timeUp: EndReason? = null,
    )

    private enum class Work { Load, Refresh, CommonSense, OwnAge, Session }

    private val onPlay: () -> Unit = { sink(TitleOverviewEvent.Play(fromStart = false)) }
    private val onRestart: () -> Unit = { sink(TitleOverviewEvent.Play(fromStart = true)) }
    private val onToggleFavorite: () -> Unit = { sink(TitleOverviewEvent.FavoriteToggled) }
    private val onShowOverview: () -> Unit = { sink(TitleOverviewEvent.OverviewShown(open = true)) }
    private val onCloseOverview: () -> Unit = { sink(TitleOverviewEvent.OverviewShown(open = false)) }
    private val onTimeUpOk: () -> Unit = { sink(TitleOverviewEvent.TimeUpOk) }

    // ── Start ──────────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onStart() {
        val itemId = key<TitleOverview>().itemId
        launchOnce(Work.Load) { load(itemId) }
        launchOnce(Work.CommonSense) { commonSense.review(itemId).collect { review -> updateInternal { copy(review = review) } } }
        launch(Work.Session) {
            clock.session.collect { session ->
                when (session) {
                    is WatchSession.Active -> updateInternal { copy(minutesLeft = session.minutesLeft, timeUp = null) }
                    is WatchSession.Ended -> updateInternal { copy(minutesLeft = 0, timeUp = session.reason) }
                }
            }
        }
        launchOnce(Work.OwnAge) { commonSense.ownAge(itemId).collect { age -> updateInternal { copy(ownAge = age) } } }
        // Coming back from the player: where it stopped changed.
        if (internalState.item != null) launch(Work.Refresh) { load(itemId) }
    }

    private suspend fun PresenterScope<Internal>.load(itemId: String) {
        when (val result = library.details(itemId)) {
            is ApiResult.Error -> updateInternal { copy(loading = false, error = result.type.message) }
            is ApiResult.Content -> {
                val item = result.value
                val next = if (item.type == ItemType.SERIES) nextEpisodeOf(item.id) else null
                updateInternal { copy(loading = false, error = null, item = item, nextEpisode = next) }
            }
        }
    }

    /** The one part-way through, else the first not watched (specials last), else the first. */
    private suspend fun nextEpisodeOf(seriesId: String): MediaItem? {
        val episodes = (library.episodes(seriesId) as? ApiResult.Content)?.value.orEmpty()
            .sortedBy { episode -> if ((episode.seasonNumber ?: 1) == 0) 1 else 0 }
        return episodes.firstOrNull { it.userData.resumePosition != null }
            ?: episodes.firstOrNull { !it.userData.played }
            ?: episodes.firstOrNull()
    }

    // ── Events in ──────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onEvent(event: TitleOverviewEvent) {
        when (event) {
            TitleOverviewEvent.TimeUpOk -> internalState.timeUp?.let { reason ->
                clock.end(reason.timeUpEnding())
                navigator.goTo(Accounts)
            }
            is TitleOverviewEvent.Play -> play(event.fromStart)
            TitleOverviewEvent.FavoriteToggled -> toggleFavorite()
            is TitleOverviewEvent.OverviewShown -> updateInternal { copy(overviewOpen = event.open) }
        }
    }

    /** Plays it (a show: its next episode) with the account's picks, from where it stopped unless [fromStart]. */
    private suspend fun PresenterScope<Internal>.play(fromStart: Boolean) {
        val state = internalState
        val target = state.nextEpisode ?: state.item ?: return
        val from: Duration? = if (fromStart) null else target.userData.resumePosition
        if (!clock.fits(target.lengthLeft(from))) return
        val picks = library.choice(target.id).picksFor(target.versions)
        navigator.push(Player(target.id, picks.versionId, picks.audioId, picks.subtitleId, startMs = from?.inWholeMilliseconds ?: 0, fromDetails = true))
    }

    private suspend fun PresenterScope<Internal>.toggleFavorite() {
        val item = internalState.item ?: return
        val favorite = !item.userData.isFavorite
        library.setFavorite(item.id, favorite)
        updateInternal { copy(item = item.copy(userData = item.userData.copy(isFavorite = favorite))) }
    }

    // ── Internal state out ─────────────────────────────────────────────────────────────────────────

    override fun Internal.toUiState() = TitleOverviewState(
        loadingMessage = phrases.message(Destination.Details, active.kind.boardAccent()).takeIf { loading },
        error = error,
        info = item?.let { shown ->
            MovieItemInfo(
                artwork = shown.artwork,
                title = shown.name,
                facts = CardFacts.of(shown, FactsStyle.Badges),
                overview = shown.overview?.takeIf { it.isNotBlank() },
                tagline = shown.tagline?.takeIf { it.isNotBlank() },
                onShowFullDescription = onShowOverview.takeIf { !shown.overview.isNullOrBlank() },
            )
        },
        review = review,
        ownAge = ownAge,
        buttons = item?.let { buttonsOf(it) }.orEmpty(),
        timeNote = minutesLeft?.let { left ->
            val target = nextEpisode ?: item
            val needed = target?.lengthLeft(target.userData.resumePosition)?.inWholeMinutes
            if (needed != null && needed > left) "Needs $needed min, only $left min left"
            else "$left min left"
        },
        overviewOpen = overviewOpen,
        onCloseOverview = onCloseOverview,
        timeUp = timeUp?.let { reason -> TimeUpNotice(reason.timeUpMessage(), onTimeUpOk) },
    )

    /** Play (or Resume, or a show's next episode), Restart when part-way, and Favourite. */
    private fun Internal.buttonsOf(item: MediaItem): List<DetailsButton> {
        val target = nextEpisode ?: item
        val resume = target.userData.resumePosition
        val playLabel = nextEpisode?.let { episode -> episode.label()?.let { "Play $it" } } ?: "Play"
        return listOfNotNull(
            if (resume != null) DetailsButton("Resume from ${resume.clock()}", R.drawable.ic_play, onPlay)
            else DetailsButton(playLabel, R.drawable.ic_play, onPlay).takeIf { item.type != ItemType.SERIES || nextEpisode != null },
            DetailsButton("Start over", R.drawable.ic_restart, onRestart).takeIf { resume != null },
            if (item.userData.isFavorite) DetailsButton("Favourite", R.drawable.ic_favorite, onToggleFavorite)
            else DetailsButton("Add to favourites", R.drawable.ic_favorite_border, onToggleFavorite),
        )
    }

    /** What's left of it to watch from [from] (unknown length: as long as can be, so it doesn't fit a timed account). */
    private fun MediaItem.lengthLeft(from: Duration?): Duration =
        runtime?.let { length -> (length - (from ?: Duration.ZERO)).coerceAtLeast(Duration.ZERO) } ?: Duration.INFINITE

    /** "S1 · E3"; null when the server didn't number it. */
    private fun MediaItem.label(): String? {
        val season = seasonNumber ?: return episodeNumber?.let { "E$it" }
        val number = episodeNumber ?: return null
        return "S$season · E$number"
    }
}
