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

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<MovieDetailsState, SharedEvents> {
        val itemId = (key as MovieDetails).itemId
        var page by rememberRetained { mutableStateOf<DetailsPage?>(null) }
        var error by rememberRetained { mutableStateOf<String?>(null) }
        var notice by rememberRetained { mutableStateOf<String?>(null) }
        // Turns false if the server says it has none (Plex).
        var favoritesSupported by rememberRetained { mutableStateOf(true) }
        var sheet by rememberRetained { mutableStateOf<OpenSheet?>(null) }
        // The address being typed to link its page by hand (null: not started, use the guess).
        var linkAddress by rememberRetained { mutableStateOf<String?>(null) }
        var linkNotice by rememberRetained { mutableStateOf<String?>(null) }
        val tracks = rememberTrackPicks(library)
        // Shows up mid-visit if a background sync rates it.
        val rating = rememberAgeRating(commonSense, itemId)
        val scope = rememberRetainedScope()

        // The first time, the whole page. Coming back keeps it, and asks again only for what the
        // player may have changed (the resume point, watched).
        StartedEffect(itemId) {
            if (page != null) {
                loadDetails.watching(itemId)?.let { now -> page = page?.withUserData { now.userData }?.copy(episodes = now.episodes) }
            } else when (val loaded = loadDetails(itemId)) {
                is ApiResult.Error -> error = loaded.type.message
                is ApiResult.Content -> {
                    tracks.start(loaded.value.picks)
                    error = null
                    page = loaded.value
                }
            }
        }

        /** Plays [id] (an episode, a trailer, an extra) with the server's default tracks, at [from]. */
        fun playVideo(id: String, from: Duration? = null) =
            navigator.push(Player(id, versionId = null, audioId = null, subtitleId = null, startMs = from?.inWholeMilliseconds ?: 0, fromDetails = true))

        /** Opens the player with the picked version, audio and subtitles, at [from] (null: the start). */
        fun playPicked(item: MediaItem, from: Duration?) = with(tracks.picks) {
            navigator.push(Player(item.id, versionId, audioId, subtitleId, startMs = from?.inWholeMilliseconds ?: 0, fromDetails = true))
        }

        /** From the resume point unless [fromStart]. A show plays its first episode (not a special). */
        fun play(page: DetailsPage, fromStart: Boolean) {
            if (page.item.type != ItemType.SERIES) playPicked(page.item, page.item.userData.resumePosition.takeIf { !fromStart })
            else page.firstEpisode?.let { first -> playVideo(first.id, first.userData.resumePosition.takeIf { !fromStart }) }
        }

        /** An on-server trailer first (it plays in our player), else the first linked one (YouTube's app). */
        fun playTrailer(page: DetailsPage) {
            val local = page.extras.firstOrNull { extra -> extra.kind == ExtraKind.TRAILER }
            if (local != null) return playVideo(local.id)
            val remote = page.item.remoteTrailers.firstOrNull() ?: return
            if (!links.open(remote.url)) notice = "No app here can play the trailer"
        }

        /** Flips watched right away, and back if the server refuses. */
        fun toggleWatched(item: MediaItem) {
            val played = !item.userData.played
            page = page?.withUserData { copy(played = played) }
            notice = null
            scope.launch {
                if (library.setPlayed(item.id, played) is ApiResult.Error) {
                    page = page?.withUserData { copy(played = !played) }
                    notice = "Couldn't mark as ${if (played) "watched" else "unwatched"}"
                }
            }
        }

        /** Flips favourite right away, and back if the server refuses; hides it if the server has none. */
        fun toggleFavorite(item: MediaItem) {
            val favorite = !item.userData.isFavorite
            page = page?.withUserData { copy(isFavorite = favorite) }
            notice = null
            scope.launch {
                val result = library.setFavorite(item.id, favorite)
                if (result is ApiResult.Error) {
                    page = page?.withUserData { copy(isFavorite = !favorite) }
                    if (result.type is ApiError.NotSupported) favoritesSupported = false else notice = "Couldn't update favourites"
                }
            }
        }

        /** Sends the typed (or guessed) page to be read in the background; the badge shows when it's in. */
        fun lookUpLinkedPage(item: MediaItem) {
            val address = (linkAddress ?: guessedPage(item)).trim()
            if (!isCommonSenseReviewUrl(address)) {
                linkNotice = "That isn't a Common Sense review address (…/movie-reviews/… or …/tv-reviews/…)"
                return
            }
            sync.linkPage(item.id, address)
            linkNotice = "Looking it up in the background: the rating shows here when it's in (a few minutes)"
        }

        fun buttonPressed(action: DetailsAction, page: DetailsPage) = when (action) {
            DetailsAction.Play -> play(page, fromStart = false)
            DetailsAction.Restart -> play(page, fromStart = true)
            DetailsAction.Trailer -> playTrailer(page)
            DetailsAction.Watched -> toggleWatched(page.item)
            DetailsAction.Favorite -> toggleFavorite(page.item)
            DetailsAction.MediaInfo -> sheet = OpenSheet.MediaInfo
        }

        fun cardPressed(event: MovieDetailsEvent.CardClicked, page: DetailsPage) {
            when (event.shelf) {
                DetailsShelf.Episodes -> page.episodes.firstOrNull { it.id == event.id }?.let { playVideo(it.id, it.userData.resumePosition) }
                DetailsShelf.Chapters -> page.item.chapters.getOrNull(event.index)?.let { chapter -> playPicked(page.item, chapter.start) }
                DetailsShelf.Extras -> playVideo(event.id)
                // No person screen yet.
                DetailsShelf.CastAndCrew -> Log.d(TAG, "person: ${event.id}")
                DetailsShelf.MoreLikeThis -> Unit // MediaSelected
            }
        }

        val eventSink = rememberEventSink<SharedEvents> { event ->
            when (event) {
                // A similar title: a movie or show opens its own details page on top of this one.
                is SharedEvents.MediaSelected -> when (event.media.type) {
                    ItemType.MOVIE, ItemType.SERIES -> navigator.push(MovieDetails(event.media.id))
                    ItemType.EPISODE, ItemType.VIDEO -> playVideo(event.media.id, event.media.userData.resumePosition)
                }
                is MovieDetailsEvent.ButtonClicked -> page?.let { buttonPressed(event.action, it) }
                is MovieDetailsEvent.OptionPicked -> page?.let { tracks.pick(it.item, event.setting, event.id) }
                is MovieDetailsEvent.CardClicked -> page?.let { cardPressed(event, it) }
                MovieDetailsEvent.OverviewClicked -> sheet = OpenSheet.Overview
                MovieDetailsEvent.CommonSenseClicked -> {
                    sheet = OpenSheet.CommonSense
                    linkNotice = null
                }
                MovieDetailsEvent.SheetClosed -> sheet = null
                is MovieDetailsEvent.LinkAddressChanged -> {
                    linkAddress = event.address
                    linkNotice = null
                }
                MovieDetailsEvent.LinkLookUpClicked -> page?.let { lookUpLinkedPage(it.item) }
                else -> Unit
            }
        }

        val shown = page
        val picks = tracks.picks
        return Screen(
            MovieDetailsState(
                loadingMessage = rememberLoadingMessage(phrases, Destination.Details, active.kind.boardAccent(), loading = shown == null && error == null),
                error = error,
                itemInfo = remember(shown) { shown?.let { itemInfoOf(it.item) } },
                playback = remember(shown?.item?.versions, picks) { playbackChoicesOf(shown?.item?.versions.orEmpty(), picks.versionId, picks.audioId, picks.subtitleId) },
                actions = DetailsActions(buttons = remember(shown, favoritesSupported) { shown?.let { buttonsOf(it, favoritesSupported) }.orEmpty() }, notice = notice),
                shelves = remember(shown) { shown?.let(::shelvesOf).orEmpty() },
                sheet = if (shown == null) null else when (sheet) {
                    null -> null
                    OpenSheet.Overview -> DetailsSheet.Overview
                    OpenSheet.MediaInfo -> DetailsSheet.MediaInfo
                    OpenSheet.CommonSense -> rating.review?.let { DetailsSheet.CommonSense(it) }
                        ?: DetailsSheet.LinkPage(address = linkAddress ?: guessedPage(shown.item), notice = linkNotice)
                },
                commonSense = rating.review,
                ownAge = rating.ownAge,
            ),
            eventSink,
        )
    }

    /** The likeliest review page for [item], to start the address from. */
    private fun guessedPage(item: MediaItem): String = commonSenseReviewUrl(item.name, show = item.type == ItemType.SERIES)
}

private inline fun DetailsPage.withUserData(change: UserData.() -> UserData) = copy(item = item.copy(userData = item.userData.change()))
