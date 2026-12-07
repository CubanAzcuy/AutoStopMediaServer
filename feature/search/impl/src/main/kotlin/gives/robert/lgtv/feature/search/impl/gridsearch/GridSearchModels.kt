package gives.robert.lgtv.feature.search.impl.gridsearch

import gives.robert.lgtv.ui.glass.TimeUpNotice
import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.ui.shelf.PosterTile

/**
 * The grid look's search: what's typed ([query]), and what matches as tiles ([tiles]; null before
 * a search). [message]: "Looking…", "Nothing called that", or a hint, in place of tiles.
 */
data class GridSearchState(
    val query: String = "",
    val tiles: List<PosterTile>? = null,
    val message: String? = null,
    val onQueryChange: (String) -> Unit = {},
    /** A timed account's "Time's up" (blocks the page until OK); null otherwise. */
    val timeUp: TimeUpNotice? = null,
) : UiState

sealed interface GridSearchEvent : UiEvent {
    data class QueryChanged(val query: String) : GridSearchEvent

    /** A tile's OK. */
    data class Play(val item: MediaItem) : GridSearchEvent

    /** OK on "Time's up": the session ends. */
    data object TimeUpOk : GridSearchEvent
}
