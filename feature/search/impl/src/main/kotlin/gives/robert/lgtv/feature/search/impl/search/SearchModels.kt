package gives.robert.lgtv.feature.search.impl.search

import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.sdk.api.library.MediaItem

/**
 * The Search tab, under Main's search field. The screen shows one of: [working] (after search
 * was pressed or something was said: what it's doing, "Searching for “dune”…"), [results],
 * [error] (it failed), or a hint (nothing asked yet). Typing searches quietly: the last results
 * stay until new ones come. [modelNote] says how the on-device model is doing, if it matters.
 */
data class SearchState(
    val working: String? = null,
    val error: String? = null,
    val results: SearchResults? = null,
    val modelNote: String? = null,
    /** Why OK on a card didn't play it (a sheet until OK); null otherwise. */
    val notice: String? = null,
    /** A timed account's "Time's up": why (blocks the page until OK); null otherwise. */
    val timeUp: EndReason? = null,
) : UiState

/**
 * What a search found: [heading] says what was searched ("Results for dune", or "Best matches"
 * for a spoken search), [heard] what was said into the mic and [guesses] the titles the model
 * named for it (spoken only), and the [items]; when there are none, [nothingFound] says so.
 */
data class SearchResults(
    val heading: String,
    val heard: String?,
    val guesses: String?,
    val nothingFound: String,
    val items: List<MediaItem>,
)

/** The Search tab's own events, on top of the [SharedEvents] every tab under Main has. */
sealed interface SearchEvent : SharedEvents {
    /** OK on the sheet saying why a card didn't play. */
    data object NoticeClosed : SearchEvent

    /** OK on "Time's up": the session ends. */
    data object TimeUpOk : SearchEvent
}
