package gives.robert.lgtv.feature.search.impl.gridsearch

import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.sdk.api.library.MediaItem

/**
 * The grid look's search: what's typed ([query]), and what matches ([results]; null before
 * a search). [message]: "Looking…", "Nothing called that", or a hint, in place of tiles.
 */
data class GridSearchState(
    val query: String = "",
    val results: List<MediaItem>? = null,
    val message: String? = null,
    /** A timed account's "Time's up": why (blocks the page until OK); null otherwise. */
    val timeUp: EndReason? = null,
) : UiState

sealed interface GridSearchEvent : UiEvent {
    data class QueryChanged(val query: String) : GridSearchEvent

    /** A tile's OK. */
    data class Play(val item: MediaItem) : GridSearchEvent

    /** OK on "Time's up": the session ends. */
    data object TimeUpOk : GridSearchEvent
}
