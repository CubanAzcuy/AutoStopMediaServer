package gives.robert.lgtv.feature.home.impl

import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.Shelves
import gives.robert.lgtv.ui.LoadingMessage

/**
 * [opened]: the first load finished. [shelves]: in display order, each a key (the screen picks its
 * localized title) and the items to show as cards; empty until loaded, and shelves with nothing in
 * them are left out. [error]: why it failed, if it did.
 */
data class HomeState(
    val title: String = "Home",
    val opened: Boolean = false,
    /** While loading: what the loading board says. Null once loaded (or failed). */
    val loadingMessage: LoadingMessage? = null,
    val shelves: Shelves = emptyMap(),
    val spotlight: List<MediaItem> = emptyList(),
    /** The grid look's Home: one grid of posters, shortest first; null for every other look. Its Search button opens the grid's own search. */
    val grid: List<GridTitle>? = null,
    val error: String? = null,
    /** Why OK on a title didn't play it (a sheet until OK); null otherwise. */
    val notice: String? = null,
    /** A timed account's "Time's up": why (blocks the page until OK); null otherwise. */
    val timeUp: EndReason? = null,
) : UiState

/** One title in the grid: [item], and whether it can play in the time left ([available]). */
data class GridTitle(val item: MediaItem, val available: Boolean)

/** Home's own events, on top of the [SharedEvents] every tab under Main has. */
sealed interface HomeEvent : SharedEvents {
    /** The grid's Search button. */
    data object SearchClicked : HomeEvent

    /** OK on the sheet saying why a title didn't play. */
    data object NoticeClosed : HomeEvent

    /** OK on "Time's up": the session ends. */
    data object TimeUpOk : HomeEvent
}
