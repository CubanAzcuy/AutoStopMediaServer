package gives.robert.lgtv.ui.shelf

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.gestures.BringIntoViewSpec
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import kotlinx.coroutines.launch

// Rules for how far a list scrolls when focus moves to something in it. Compose asks the rule in
// LocalBringIntoViewSpec ("how far should I scroll?"); TV's default stops the focused item 30% in.
// Provide one around a list: CompositionLocalProvider(LocalBringIntoViewSpec provides CenterOnFocus) { … }

/** The focused card stops in the middle of the row. */
@OptIn(ExperimentalFoundationApi::class)
val CenterOnFocus: BringIntoViewSpec = object : BringIntoViewSpec {
    override fun calculateScrollDistance(offset: Float, size: Float, containerSize: Float): Float =
        offset - (containerSize - size) / 2f
}

/** No scrolling if the focused item is already fully in view; otherwise just far enough to show it. */
@OptIn(ExperimentalFoundationApi::class)
val ScrollOnlyIfNeeded: BringIntoViewSpec = object : BringIntoViewSpec {
    override fun calculateScrollDistance(offset: Float, size: Float, containerSize: Float): Float = when {
        offset >= 0f && offset + size <= containerSize -> 0f
        offset < 0f || size > containerSize -> offset
        else -> offset + size - containerSize
    }
}

/**
 * Never scrolls for focus. For a page that scrolls by whole sections instead: each section scrolls
 * itself into place with [scrollsTo]. Put a row rule (e.g. [rememberPeekOnFocus]) back inside rows.
 */
@OptIn(ExperimentalFoundationApi::class)
val NoScroll: BringIntoViewSpec = object : BringIntoViewSpec {
    override fun calculateScrollDistance(offset: Float, size: Float, containerSize: Float): Float = 0f
}

/**
 * The focused card stops with its left edge [lead] from the row's left, so the card before it
 * still peeks in. [lead] is dp and the rule works in pixels, so this reads the density.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun rememberPeekOnFocus(lead: Dp): BringIntoViewSpec {
    val leadPx = with(LocalDensity.current) { lead.toPx() }
    return remember(leadPx) {
        object : BringIntoViewSpec {
            // offset = the card's left edge now; move it to leadPx.
            override fun calculateScrollDistance(offset: Float, size: Float, containerSize: Float): Float = offset - leadPx
        }
    }
}

/** When focus comes into this section, scroll [listState] so item [index] is at the top. */
@Composable
fun Modifier.scrollsTo(listState: LazyListState, index: Int): Modifier {
    val scope = rememberCoroutineScope()
    return onFocusChanged { if (it.hasFocus) scope.launch { listState.animateScrollToItem(index) } }
}
