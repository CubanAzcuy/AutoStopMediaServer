package gives.robert.lgtv.feature.moviedetails.impl.details

import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.sdk.api.library.Artwork
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.ui.LoadingMessage
import gives.robert.lgtv.ui.playback.PlaybackChoices
import gives.robert.lgtv.ui.playback.PlaybackSetting
import gives.robert.lgtv.ui.shelf.CardFacts
import gives.robert.lgtv.ui.shelf.PersonCardItem
import gives.robert.lgtv.ui.shelf.StillCardItem

/**
 * A movie's or show's details page, by section. Everything is ready to show.
 *
 * The screen shows one of: [itemInfo] (loaded), [error] (failed), or [loadingMessage] (loading).
 * Loaded, from the top:
 * - [itemInfo]: title art, badges and facts, overview.
 * - [playback]: what Play will use (version, audio, subtitles), as chips; picking one changes it.
 * - [actions]: the buttons (Play / Resume, Restart, Trailer…) and a notice after one failed or didn't fit.
 * - [shelves]: Episodes (a show), Cast & crew, Chapters (a movie), Extras, More like this; each with its kind of row.
 * - [sheet]: the sheet open over the page, if any.
 */
data class MovieDetailsState(
    val loadingMessage: LoadingMessage? = null,
    val error: String? = null,
    val itemInfo: MovieItemInfo? = null,
    val playback: PlaybackChoices = emptyMap(),
    val actions: DetailsActions = DetailsActions(),
    val shelves: DetailsShelves = emptyMap(),
    val sheet: DetailsSheet? = null,
    /** Common Sense Media's review, once a sync has found one (the badge; OK opens the breakdown). */
    val commonSense: CommonSenseReview? = null,
    /** The age set by hand: shown in place of Common Sense's, with the mark in red. */
    val ownAge: Int? = null,
    /** Whether OK on the age badge may link a review by hand (the owner only). */
    val canLinkReview: Boolean = false,
    /** A timed account's "Time's up": why (blocks the page until OK); null otherwise. */
    val timeUp: EndReason? = null,
) : UiState

/**
 * The top of the page: [facts] are the badges (rating, resolution, HDR) then "1992 · 2h 10m ·
 * Western".
 */
data class MovieItemInfo(
    val artwork: Artwork,
    val title: String,
    val facts: CardFacts,
    val overview: String?,
    val tagline: String?,
)

/** The buttons under the overview, in order, and [notice]: a short message after one failed. */
data class DetailsActions(
    val buttons: List<DetailsButton> = emptyList(),
    val notice: String? = null,
)

/** The sheet open over the page. BACK closes it. */
sealed interface DetailsSheet {
    /** The whole overview. */
    data object Overview : DetailsSheet

    /** What will play, in full. */
    data object MediaInfo : DetailsSheet

    /** Common Sense's breakdown. */
    data class CommonSense(val review: CommonSenseReview) : DetailsSheet

    /**
     * No review yet: linking its Common Sense page by hand. [address] (starts as the likeliest
     * page), and [notice] once it's sent ("Looking it up…") or when the address isn't a review page.
     */
    data class LinkPage(val address: String, val notice: String?) : DetailsSheet
}

/** What a button under the overview does. The screen picks its icon. */
enum class DetailsAction { Play, Restart, Trailer, Watched, Favorite, MediaInfo }

/** One button under the overview: what it does, its [label] ("Resume from 42:10"), and whether it's [on] (watched, a favourite). */
data class DetailsButton(val action: DetailsAction, val label: String, val on: Boolean = false)

/** The page's shelves, in display order. The screen localizes the titles. */
enum class DetailsShelf { Episodes, CastAndCrew, Chapters, Extras, MoreLikeThis }

/** Each shelf's content; insertion-ordered, empty shelves left out. */
typealias DetailsShelves = Map<DetailsShelf, ShelfContent>

/** What a shelf holds; each kind has its own row (people, stills, or title cards like Home's). */
sealed interface ShelfContent {
    data class People(val people: List<PersonCardItem>) : ShelfContent
    data class Stills(val stills: List<StillCardItem>) : ShelfContent
    data class Titles(val titles: List<MediaItem>) : ShelfContent
}

/** The page's own events, on top of the [SharedEvents] (More like this sends MediaSelected). */
sealed interface MovieDetailsEvent : SharedEvents {
    /** OK on a button under the overview. */
    data class ButtonClicked(val action: DetailsAction) : MovieDetailsEvent

    /** A version, audio track or subtitles picked, by [id] (null: subtitles off). */
    data class OptionPicked(val setting: PlaybackSetting, val id: String?) : MovieDetailsEvent

    /** OK on a card: the one with [id], at [index] on its [shelf]. */
    data class CardClicked(val shelf: DetailsShelf, val index: Int, val id: String) : MovieDetailsEvent
    data object OverviewClicked : MovieDetailsEvent

    /** The age badge: the breakdown, or without a review yet, linking its page. */
    data object CommonSenseClicked : MovieDetailsEvent
    data object SheetClosed : MovieDetailsEvent
    data class LinkAddressChanged(val address: String) : MovieDetailsEvent
    data object LinkLookUpClicked : MovieDetailsEvent

    /** OK on "Time's up": the session ends. */
    data object TimeUpOk : MovieDetailsEvent
}
