package gives.robert.lgtv.feature.moviedetails.impl.details

import android.util.Log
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
import gives.robert.lgtv.commonsense.api.CommonSenseSync
import gives.robert.lgtv.commonsense.api.commonSenseReviewUrl
import gives.robert.lgtv.commonsense.api.isCommonSenseReviewUrl
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.api.Picks
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.feature.main.api.rememberTrackPicks
import gives.robert.lgtv.feature.main.api.rememberWatchTime
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.feature.moviedetails.impl.doesntFitNote
import gives.robert.lgtv.feature.moviedetails.impl.lengthFrom
import gives.robert.lgtv.feature.moviedetails.impl.rewindRefusal
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.navigation.ExternalLinks
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.StartedEffect
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.presenter.rememberRetainedScope
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.Extra
import gives.robert.lgtv.sdk.api.library.ExtraKind
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.UserData
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.boardAccent
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.ui.playback.playbackChoicesOf
import gives.robert.lgtv.ui.rememberLoadingMessage
import gives.robert.lgtv.ui.shelf.lengthLeft
import kotlin.time.Duration
import kotlinx.coroutines.launch

/**
 * A movie's or a show's details page: loads the item (with its versions, people and chapters),
 * its extras and similar titles together (and a show's episodes), keeps which version / audio /
 * subtitles are picked, and runs the buttons. Play opens the player (a show: its first episode);
 * Trailer and extras play in the player, a YouTube trailer opens in the YouTube app. A timed
 * account only starts what fits in the time left, and gets "Time's up" here too; once rewind is off
 * ([rewindRefusal]) it can't start a title before its resume point. Only the owner
 * links a title's Common Sense page.
 */
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(MovieDetailsPresenter::class)
@Inject
class MovieDetailsPresenter(
    /** Who's signed in, where. */
    private val active: AccountSession,
    /** The account's marks and picks per title. */
    private val library: LibraryRepository,
    private val loadDetails: LoadDetails,
    private val phrases: LoadingPhrases,
    private val links: ExternalLinks,
    private val commonSense: CommonSenseRatings,
    private val sync: CommonSenseSync,
    /** A timed sub account's time: only what fits can play. */
    private val clock: WatchClock,
) : Presenter<SharedEvents, MovieDetailsState> {

    companion object {
        private const val TAG = "MovieDetailsPresenter"
    }

    /** Linking a review by hand changes its age for every profile: the owner's only. */
    private val canLinkReview = active is PrimaryAccountOwner

    /** The sheet open over the page. Common Sense: its breakdown, or without a review yet, linking its page. */
    private enum class OpenSheet { Overview, MediaInfo, CommonSense }

    /** What the page keeps, changed with `copy`. */
    private data class Kept(
        val page: DetailsPage? = null,
        val error: String? = null,
        val notice: String? = null,
        /** Turns false if the server says it has none (Plex). */
        val favoritesSupported: Boolean = true,
        val sheet: OpenSheet? = null,
        /** The address being typed to link its page by hand (null: not started, use the guess). */
        val linkAddress: String? = null,
        val linkNotice: String? = null,
    ) {
        fun withUserData(change: UserData.() -> UserData) = copy(page = page?.withUserData(change))
    }

    /**
     * Something to play: the [player] for it, how long it has to go ([length]; null: unknown), and
     * where the title stopped before ([resume]; null: nowhere to go back from).
     */
    private data class Start(val player: Player, val length: Duration?, val resume: Duration? = null)

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<MovieDetailsState, SharedEvents> {
        val itemId = (key as MovieDetails).itemId
        var kept by rememberRetained { mutableStateOf(Kept()) }
        val tracks = rememberTrackPicks(library)
        // Shows up mid-visit if a background sync rates it.
        val rating = rememberAgeRating(commonSense, itemId)
        val scope = rememberRetainedScope()
        val time = rememberWatchTime(clock, navigator)

        // The first time, the whole page. Coming back keeps it, and asks again only for what the
        // player may have changed (the resume point, watched).
        StartedEffect(itemId) {
            if (kept.page != null) {
                loadDetails.watching(itemId)?.let { now ->
                    kept = kept.copy(page = kept.page?.withUserData { now.userData }?.copy(episodes = now.episodes))
                }
            } else when (val loaded = loadDetails(itemId)) {
                is ApiResult.Error -> kept = kept.copy(error = loaded.type.message)
                is ApiResult.Content -> {
                    tracks.start(loaded.value.picks)
                    kept = kept.copy(page = loaded.value, error = null)
                }
            }
        }

        val eventSink = rememberEventSink<SharedEvents> { event ->
            when (event) {
                // A similar title: a movie or show opens its own details page on top of this one.
                is SharedEvents.MediaSelected -> when (event.media.type) {
                    ItemType.MOVIE, ItemType.SERIES -> navigator.push(MovieDetails(event.media.id))
                    ItemType.EPISODE, ItemType.VIDEO -> {
                        val start = Start(playerFor(event.media.id, event.media.userData.resumePosition), event.media.lengthLeft())
                        kept = kept.copy(notice = startIfItFits(start, navigator, time.minutesLeft))
                    }
                }
                is MovieDetailsEvent.ButtonClicked -> kept.page?.let { page ->
                    when (event.action) {
                        DetailsAction.Play, DetailsAction.Restart -> startOf(page, tracks.picks, fromStart = event.action == DetailsAction.Restart)
                            ?.let { start -> kept = kept.copy(notice = startIfItFits(start, navigator, time.minutesLeft)) }
                        // An on-server trailer first (it plays in our player), else the first linked one (YouTube's app).
                        DetailsAction.Trailer -> {
                            val local = page.extras.firstOrNull { extra -> extra.kind == ExtraKind.TRAILER }
                            val remote = page.item.remoteTrailers.firstOrNull()
                            if (local != null) kept = kept.copy(notice = startIfItFits(startOf(local), navigator, time.minutesLeft))
                            else if (remote != null && !links.open(remote.url)) kept = kept.copy(notice = "No app here can play the trailer")
                        }
                        // Both flip right away, and back if the server refuses.
                        DetailsAction.Watched -> {
                            val played = !page.item.userData.played
                            kept = kept.withUserData { copy(played = played) }.copy(notice = null)
                            scope.launch {
                                if (library.setPlayed(page.item.id, played) is ApiResult.Error) {
                                    kept = kept.withUserData { copy(played = !played) }.copy(notice = "Couldn't mark as ${if (played) "watched" else "unwatched"}")
                                }
                            }
                        }
                        DetailsAction.Favorite -> {
                            val favorite = !page.item.userData.isFavorite
                            kept = kept.withUserData { copy(isFavorite = favorite) }.copy(notice = null)
                            scope.launch {
                                val result = library.setFavorite(page.item.id, favorite)
                                if (result is ApiResult.Error) {
                                    val before = kept.withUserData { copy(isFavorite = !favorite) }
                                    // Hidden if the server has none.
                                    kept = if (result.type is ApiError.NotSupported) before.copy(favoritesSupported = false) else before.copy(notice = "Couldn't update favourites")
                                }
                            }
                        }
                        DetailsAction.MediaInfo -> kept = kept.copy(sheet = OpenSheet.MediaInfo)
                    }
                }
                is MovieDetailsEvent.OptionPicked -> kept.page?.let { tracks.pick(it.item, event.setting, event.id) }
                is MovieDetailsEvent.CardClicked -> kept.page?.let { page -> startOf(event, page, tracks.picks) }
                    ?.let { start -> kept = kept.copy(notice = startIfItFits(start, navigator, time.minutesLeft)) }
                MovieDetailsEvent.OverviewClicked -> kept = kept.copy(sheet = OpenSheet.Overview)
                MovieDetailsEvent.CommonSenseClicked -> if (rating.review != null || canLinkReview) kept = kept.copy(sheet = OpenSheet.CommonSense, linkNotice = null) else Unit
                MovieDetailsEvent.SheetClosed -> kept = kept.copy(sheet = null)
                is MovieDetailsEvent.LinkAddressChanged -> kept = kept.copy(linkAddress = event.address, linkNotice = null)
                // The typed (or guessed) page is read in the background; the badge shows when it's in.
                MovieDetailsEvent.LinkLookUpClicked -> kept.page?.takeIf { canLinkReview }?.let { page ->
                    val address = (kept.linkAddress ?: guessedPage(page.item)).trim()
                    val isReview = isCommonSenseReviewUrl(address)
                    if (isReview) sync.linkPage(page.item.id, address)
                    kept = kept.copy(
                        linkNotice = if (isReview) "Looking it up in the background: the rating shows here when it's in (a few minutes)"
                        else "That isn't a Common Sense review address (…/movie-reviews/… or …/tv-reviews/…)",
                    )
                }
                MovieDetailsEvent.TimeUpOk -> time.confirmTimeUp()
                else -> Unit
            }
        }

        val shown = kept.page
        val picks = tracks.picks
        return Screen(
            MovieDetailsState(
                loadingMessage = rememberLoadingMessage(phrases, Destination.Details, active.kind.boardAccent(), loading = shown == null && kept.error == null),
                error = kept.error,
                itemInfo = remember(shown) { shown?.let { itemInfoOf(it.item) } },
                playback = remember(shown?.item?.versions, picks) { playbackChoicesOf(shown?.item?.versions.orEmpty(), picks.versionId, picks.audioId, picks.subtitleId) },
                actions = DetailsActions(buttons = remember(shown, kept.favoritesSupported) { shown?.let { buttonsOf(it, kept.favoritesSupported) }.orEmpty() }, notice = kept.notice),
                shelves = remember(shown) { shown?.let(::shelvesOf).orEmpty() },
                sheet = if (shown == null) null else when (kept.sheet) {
                    null -> null
                    OpenSheet.Overview -> DetailsSheet.Overview
                    OpenSheet.MediaInfo -> DetailsSheet.MediaInfo
                    OpenSheet.CommonSense -> rating.review?.let { DetailsSheet.CommonSense(it) }
                        ?: DetailsSheet.LinkPage(address = kept.linkAddress ?: guessedPage(shown.item), notice = kept.linkNotice).takeIf { canLinkReview }
                },
                commonSense = rating.review,
                ownAge = rating.ownAge,
                canLinkReview = canLinkReview,
                timeUp = time.timeUp,
            ),
            eventSink,
        )
    }

    /** Plays [start] if it fits in the time left and doesn't go back while rewind is off; if not, returns why. */
    private fun startIfItFits(start: Start, navigator: Navigator, minutesLeft: Int?): String? {
        rewindRefusal(clock.session.value, start.player.startMs, start.resume)?.let { refusal -> return refusal }
        if (!clock.fits(start.length ?: Duration.INFINITE)) return doesntFitNote(start.length, minutesLeft)
        navigator.push(start.player)
        return null
    }

    /** The page's title: from the resume point unless [fromStart]. A show plays its first episode (not a special). */
    private fun startOf(page: DetailsPage, picks: Picks, fromStart: Boolean): Start? {
        if (page.item.type != ItemType.SERIES) {
            val from = page.item.userData.resumePosition.takeIf { !fromStart }
            return Start(playerFor(page.item, picks, from), page.item.lengthFrom(from), page.item.userData.resumePosition)
        }
        val first = page.firstEpisode ?: return null
        val from = first.userData.resumePosition.takeIf { !fromStart }
        return Start(playerFor(first.id, from), first.lengthFrom(from), first.userData.resumePosition)
    }

    /** What a card plays, or null if it doesn't play. */
    private fun startOf(card: MovieDetailsEvent.CardClicked, page: DetailsPage, picks: Picks): Start? = when (card.shelf) {
        DetailsShelf.Episodes -> page.episodes.firstOrNull { it.id == card.id }
            ?.let { Start(playerFor(it.id, it.userData.resumePosition), it.lengthFrom(it.userData.resumePosition)) }
        DetailsShelf.Chapters -> page.item.chapters.getOrNull(card.index)
            ?.let { chapter -> Start(playerFor(page.item, picks, chapter.start), page.item.lengthFrom(chapter.start), page.item.userData.resumePosition) }
        DetailsShelf.Extras -> page.extras.firstOrNull { it.id == card.id }?.let { extra -> startOf(extra) }
        // No person screen yet.
        DetailsShelf.CastAndCrew -> {
            Log.d(TAG, "person: ${card.id}")
            null
        }
        DetailsShelf.MoreLikeThis -> null // MediaSelected
    }

    /** A trailer or another bonus video. */
    private fun startOf(extra: Extra) = Start(playerFor(extra.id), extra.runtime?.takeIf { it.isPositive() })

    /** With the picked version, audio and subtitles, at [from] (null: the start). */
    private fun playerFor(item: MediaItem, picks: Picks, from: Duration?) =
        Player(item.id, picks.versionId, picks.audioId, picks.subtitleId, startMs = from?.inWholeMilliseconds ?: 0, fromDetails = true)

    /** An episode, a trailer or an extra, with the server's default tracks, at [from]. */
    private fun playerFor(id: String, from: Duration? = null) =
        Player(id, versionId = null, audioId = null, subtitleId = null, startMs = from?.inWholeMilliseconds ?: 0, fromDetails = true)

    /** The likeliest review page for [item], to start the address from. */
    private fun guessedPage(item: MediaItem): String = commonSenseReviewUrl(item.name, show = item.type == ItemType.SERIES)
}

private fun DetailsPage.withUserData(change: UserData.() -> UserData) = copy(item = item.copy(userData = item.userData.change()))
