package gives.robert.lgtv.feature.moviedetails.impl.details

import androidx.annotation.DrawableRes
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.sdk.api.library.Artwork
import gives.robert.lgtv.sdk.api.library.Chapter
import gives.robert.lgtv.sdk.api.library.Extra
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.Person
import gives.robert.lgtv.ui.LoadingMessage
import gives.robert.lgtv.ui.playback.PlaybackChoices
import gives.robert.lgtv.ui.shelf.CardFacts
import gives.robert.lgtv.ui.shelf.InteractiveMediaItem
import gives.robert.lgtv.ui.shelf.PersonCardItem
import gives.robert.lgtv.ui.shelf.StillCardItem

/**
 * A movie's or show's details page, by section. Everything is ready to show; actions are callbacks the
 * presenter made once (the screen has no sink).
 *
 * The screen shows one of: [itemInfo] (loaded), [error] (failed), or [loadingMessage] (loading).
 * Loaded, from the top:
 * - [itemInfo]: title art, badges and facts, overview.
 * - [playback]: what Play will use (version, audio, subtitles), as chips; picking one changes it.
 * - [actions]: the buttons (Play / Resume, Restart, Trailer…) and a notice after one failed.
 * - [shelves]: Episodes (a show), Cast & crew, Chapters (a movie), Extras, More like this; each with its kind of row.
 * - [sheets]: which sheet is open over the page (the full overview, media info).
 */
data class MovieDetailsState(
    val loadingMessage: LoadingMessage? = null,
    val error: String? = null,
    val itemInfo: MovieItemInfo? = null,
    val playback: PlaybackChoices = emptyMap(),
    val actions: DetailsActions = DetailsActions(),
    val shelves: DetailsShelves = emptyMap(),
    val sheets: DetailsSheets = DetailsSheets(),
    /** Common Sense Media's review, once a sync has found one (the badge; OK opens the breakdown). */
    val commonSense: CommonSenseReview? = null,
    /** The age set by hand: shown in place of Common Sense's, with the mark in red. */
    val ownAge: Int? = null,
    val onCommonSense: () -> Unit = {},
) : UiState

/**
 * The top of the page: [facts] are the badges (rating, resolution, HDR) then "1992 · 2h 10m ·
 * Western". [onShowFullDescription] opens the whole overview; null when there's none.
 */
data class MovieItemInfo(
    val artwork: Artwork,
    val title: String,
    val facts: CardFacts,
    val overview: String?,
    val tagline: String?,
    val onShowFullDescription: (() -> Unit)?,
)

/** The buttons under the overview, in order, and [notice]: a short message after one failed. */
data class DetailsActions(
    val buttons: List<DetailsButton> = emptyList(),
    val notice: String? = null,
)

/** The sheets that open over the page, and how each closes (BACK). */
data class DetailsSheets(
    val overviewOpen: Boolean = false,
    val onCloseOverview: () -> Unit = {},
    val mediaInfoOpen: Boolean = false,
    val onCloseMediaInfo: () -> Unit = {},
    val commonSenseOpen: Boolean = false,
    val onCloseCommonSense: () -> Unit = {},
    /** No review yet: the sheet for linking its Common Sense page by hand; null while closed. */
    val linkPage: LinkPageSheet? = null,
)

/**
 * Linking a title's Common Sense page by hand: [address] (starts as the likeliest page), and
 * [notice] once it's sent ("Looking it up…") or when the address isn't a review page.
 */
data class LinkPageSheet(
    val address: String,
    val notice: String?,
    val onAddressChange: (String) -> Unit,
    val onLookUp: () -> Unit,
    val onClose: () -> Unit,
)

/** One button under the overview: [label] ("Resume from 42:10"), its icon, its action. */
data class DetailsButton(
    val label: String,
    @param:DrawableRes val iconRes: Int,
    val onClick: () -> Unit,
)

/** The page's shelves, in display order. The screen localizes the titles. */
enum class DetailsShelf { Episodes, CastAndCrew, Chapters, Extras, MoreLikeThis }

/** Each shelf's content; insertion-ordered, empty shelves left out. */
typealias DetailsShelves = Map<DetailsShelf, ShelfContent>

/** What a shelf holds; each kind has its own row (people, stills, or title cards like Home's). */
sealed interface ShelfContent {
    data class People(val people: List<PersonCardItem>) : ShelfContent
    data class Stills(val stills: List<StillCardItem>) : ShelfContent
    data class Titles(val titles: List<InteractiveMediaItem>) : ShelfContent
}

/** The page's own events, on top of the [SharedEvents] (More like this sends MediaSelected). */
sealed interface MovieDetailsEvent : SharedEvents {
    data class Play(val fromStart: Boolean) : MovieDetailsEvent
    data class VersionSelected(val versionId: String) : MovieDetailsEvent
    data class AudioSelected(val trackId: String) : MovieDetailsEvent

    /** Null turns subtitles off. */
    data class SubtitleSelected(val trackId: String?) : MovieDetailsEvent
    data object TrailerClicked : MovieDetailsEvent
    data object WatchedToggled : MovieDetailsEvent
    data object FavoriteToggled : MovieDetailsEvent
    data class MediaInfoShown(val open: Boolean) : MovieDetailsEvent
    data class OverviewShown(val open: Boolean) : MovieDetailsEvent
    data class CommonSenseShown(val open: Boolean) : MovieDetailsEvent
    data class LinkAddressChanged(val address: String) : MovieDetailsEvent
    data object LinkLookUpClicked : MovieDetailsEvent
    data class PersonClicked(val person: Person) : MovieDetailsEvent
    data class ChapterClicked(val chapter: Chapter) : MovieDetailsEvent
    data class ExtraClicked(val extra: Extra) : MovieDetailsEvent
    data class EpisodeClicked(val episode: MediaItem) : MovieDetailsEvent
}
