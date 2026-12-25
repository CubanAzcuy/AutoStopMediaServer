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
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.feature.main.api.rememberTrackPicks
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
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
import gives.robert.lgtv.sdk.api.library.ExtraKind
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.UserData
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.boardAccent
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.ui.playback.playbackChoicesOf
import gives.robert.lgtv.ui.rememberLoadingMessage
import kotlin.time.Duration
import kotlinx.coroutines.launch

/**
 * A movie's or a show's details page: loads the item (with its versions, people and chapters),
 * its extras and similar titles together (and a show's episodes), keeps which version / audio /
 * subtitles are picked, and runs the buttons. Play opens the player (a show: its first episode);
 * Trailer and extras play in the player, a YouTube trailer opens in the YouTube app.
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
) : Presenter<SharedEvents, MovieDetailsState> {

    companion object {
        private const val TAG = "MovieDetailsPresenter"
    }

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

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<MovieDetailsState, SharedEvents> {
        val itemId = (key as MovieDetails).itemId
        var kept by rememberRetained { mutableStateOf(Kept()) }
        val tracks = rememberTrackPicks(library)
        // Shows up mid-visit if a background sync rates it.
        val rating = rememberAgeRating(commonSense, itemId)
        val scope = rememberRetainedScope()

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
                    ItemType.EPISODE, ItemType.VIDEO -> navigator.push(playerFor(event.media.id, event.media.userData.resumePosition))
                }
                is MovieDetailsEvent.ButtonClicked -> kept.page?.let { page ->
                    when (event.action) {
                        DetailsAction.Play -> playerFor(page, tracks.picks, fromStart = false)?.let { player -> navigator.push(player) }
                        DetailsAction.Restart -> playerFor(page, tracks.picks, fromStart = true)?.let { player -> navigator.push(player) }
                        // An on-server trailer first (it plays in our player), else the first linked one (YouTube's app).
                        DetailsAction.Trailer -> {
                            val local = page.extras.firstOrNull { extra -> extra.kind == ExtraKind.TRAILER }
                            val remote = page.item.remoteTrailers.firstOrNull()
                            if (local != null) navigator.push(playerFor(local.id))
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
                is MovieDetailsEvent.CardClicked -> kept.page?.let { page -> playerFor(event, page, tracks.picks) }?.let { player -> navigator.push(player) }
                MovieDetailsEvent.OverviewClicked -> kept = kept.copy(sheet = OpenSheet.Overview)
                MovieDetailsEvent.CommonSenseClicked -> kept = kept.copy(sheet = OpenSheet.CommonSense, linkNotice = null)
                MovieDetailsEvent.SheetClosed -> kept = kept.copy(sheet = null)
                is MovieDetailsEvent.LinkAddressChanged -> kept = kept.copy(linkAddress = event.address, linkNotice = null)
                // The typed (or guessed) page is read in the background; the badge shows when it's in.
                MovieDetailsEvent.LinkLookUpClicked -> kept.page?.let { page ->
                    val address = (kept.linkAddress ?: guessedPage(page.item)).trim()
                    val isReview = isCommonSenseReviewUrl(address)
                    if (isReview) sync.linkPage(page.item.id, address)
                    kept = kept.copy(
                        linkNotice = if (isReview) "Looking it up in the background: the rating shows here when it's in (a few minutes)"
                        else "That isn't a Common Sense review address (…/movie-reviews/… or …/tv-reviews/…)",
                    )
                }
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
                        ?: DetailsSheet.LinkPage(address = kept.linkAddress ?: guessedPage(shown.item), notice = kept.linkNotice)
                },
                commonSense = rating.review,
                ownAge = rating.ownAge,
            ),
            eventSink,
        )
    }

    /** The player for the page's title: from the resume point unless [fromStart]. A show plays its first episode (not a special). */
    private fun playerFor(page: DetailsPage, picks: Picks, fromStart: Boolean): Player? =
        if (page.item.type != ItemType.SERIES) playerFor(page.item, picks, page.item.userData.resumePosition.takeIf { !fromStart })
        else page.firstEpisode?.let { first -> playerFor(first.id, first.userData.resumePosition.takeIf { !fromStart }) }

    /** The player for a card, or null if it doesn't play. */
    private fun playerFor(card: MovieDetailsEvent.CardClicked, page: DetailsPage, picks: Picks): Player? = when (card.shelf) {
        DetailsShelf.Episodes -> page.episodes.firstOrNull { it.id == card.id }?.let { playerFor(it.id, it.userData.resumePosition) }
        DetailsShelf.Chapters -> page.item.chapters.getOrNull(card.index)?.let { chapter -> playerFor(page.item, picks, chapter.start) }
        DetailsShelf.Extras -> playerFor(card.id)
        // No person screen yet.
        DetailsShelf.CastAndCrew -> {
            Log.d(TAG, "person: ${card.id}")
            null
        }
        DetailsShelf.MoreLikeThis -> null // MediaSelected
    }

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
