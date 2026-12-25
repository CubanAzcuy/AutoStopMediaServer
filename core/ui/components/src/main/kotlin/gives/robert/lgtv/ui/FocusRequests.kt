package gives.robert.lgtv.ui

import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.focus.FocusRequester

// Asking for focus on something that may not be there yet (a lazy item, a sheet that's opening).
// Call these from a LaunchedEffect keyed on what says which thing is wanted.

/** How many frames [requestWhenReady] waits for its target before giving up. */
private const val FOCUS_FRAMES = 5

/**
 * Requests focus once the target is there: after a frame, and again for a few more while it isn't
 * attached. False: it never was.
 */
suspend fun FocusRequester.requestWhenReady(maxFrames: Int = FOCUS_FRAMES): Boolean {
    repeat(maxFrames) {
        withFrameNanos { }
        if (requestFocus()) return true
    }
    return false
}

/** Scrolls to item [index] when it isn't on screen: a lazy item that isn't can't take focus. */
suspend fun LazyListState.showItem(index: Int) {
    withFrameNanos { } // the list's first layout
    if (layoutInfo.visibleItemsInfo.none { item -> item.index == index }) scrollToItem(index)
}

/** [showItem] for a grid. */
suspend fun LazyGridState.showItem(index: Int) {
    withFrameNanos { }
    if (layoutInfo.visibleItemsInfo.none { item -> item.index == index }) scrollToItem(index)
}
