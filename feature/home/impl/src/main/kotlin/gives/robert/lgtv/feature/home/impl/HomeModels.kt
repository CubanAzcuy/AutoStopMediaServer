package gives.robert.lgtv.feature.home.impl

import gives.robert.lgtv.ui.glass.TimeUpNotice
import gives.robert.lgtv.ui.shelf.PosterTile
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.sdk.api.library.ShelfKey
import gives.robert.lgtv.sdk.api.library.Shelves
import gives.robert.lgtv.ui.LoadingMessage
import gives.robert.lgtv.ui.shelf.InteractiveMediaItem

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
    val shelves: DisplayShelves = emptyMap(),
    val spotlight: List<InteractiveMediaItem> = emptyList(),
    /** The grid look's Home: one grid of posters, shortest first; null for every other look. */
    val grid: List<PosterTile>? = null,
    /** Opens the grid's search (the grid look only). */
    val onSearch: (() -> Unit)? = null,
    val error: String? = null,
    /** A timed account's "Time's up" (blocks the page until OK); null otherwise. */
    val timeUp: TimeUpNotice? = null,
) : UiState

/** [Shelves] with a click per item: same keys, same order (insertion-ordered). */
typealias DisplayShelves = Map<ShelfKey, List<InteractiveMediaItem>>

data class DisplayShelf(
    val title: String,
    val mediaItems: List<InteractiveMediaItem>,
    val onclick: () -> Unit,
)

/** Home's own events, on top of the [SharedEvents] every tab under Main has. */
sealed interface HomeEvent : SharedEvents {
    /** The grid's Search button. */
    data object SearchClicked : HomeEvent

    /** OK on "Time's up": the session ends. */
    data object TimeUpOk : HomeEvent
}
