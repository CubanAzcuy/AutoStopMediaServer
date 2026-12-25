package gives.robert.lgtv.ui.shelf

import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.focusRestorer
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import gives.robert.lgtv.ui.requestWhenReady
import gives.robert.lgtv.ui.showItem

// Where focus was in a shelf or grid. A row gets it back when focus moves into it again
// (focusRestorer), and, after OK on a card opened another screen, when it comes back on screen.

/** [rememberReturnCard]: no card to go back to. */
internal const val NO_CARD = -1

private val DirectionKeys = setOf(Key.DirectionUp, Key.DirectionDown, Key.DirectionLeft, Key.DirectionRight)

/**
 * A shelf's memory, kept with the screen. Not state: nothing redraws for it, it's read as the shelf
 * (or its new list) is composed. [openedId]: the card OK was pressed on, until focus moves on.
 * [focusedId] / [focusedIndex]: the card focus was on last.
 */
internal class ShelfSpot(
    var openedId: String? = null,
    var focusedId: String? = null,
    var focusedIndex: Int = 0,
) {
    var hasFocus: Boolean = false

    /** On the card to go back to. */
    val requester = FocusRequester()

    fun focused(id: String, index: Int) {
        if (id != openedId) openedId = null
        focusedId = id
        focusedIndex = index
    }

    companion object {
        val Saver: Saver<ShelfSpot, Any> = Saver(
            save = { spot -> listOf(spot.openedId, spot.focusedId, spot.focusedIndex) },
            restore = { saved -> (saved as List<*>).let { values -> ShelfSpot(values[0] as String?, values[1] as String?, values[2] as Int) } },
        )
    }
}

@Composable
internal fun rememberShelfSpot(): ShelfSpot = rememberSaveable(saver = ShelfSpot.Saver) { ShelfSpot() }

/**
 * On the row or grid: one focus group that, with [restores], goes back to its last focused card.
 * Moving with the D-pad after an OK means it opened nothing (a notice, say), so there is nothing to
 * come back to, and focus isn't pulled to that card later.
 */
internal fun Modifier.shelfFocus(spot: ShelfSpot, restores: Boolean = true): Modifier = this
    .onFocusChanged { state -> spot.hasFocus = state.hasFocus }
    .onPreviewKeyEvent { event ->
        if (event.type == KeyEventType.KeyDown && event.key in DirectionKeys) spot.openedId = null
        false
    }
    .then(if (restores) Modifier.focusRestorer() else Modifier)
    .focusGroup()

/** On a card: remembers it, and attaches [ShelfSpot.requester] to the one to go back to ([isReturn]). */
internal fun Modifier.cardFocus(spot: ShelfSpot, id: String, index: Int, isReturn: Boolean): Modifier = this
    .then(if (isReturn) Modifier.focusRequester(spot.requester) else Modifier)
    .onFocusChanged { state -> if (state.isFocused) spot.focused(id, index) }

/**
 * Focuses the card to go back to in a row, as the row comes on screen or gets a new [listState]
 * while it has focus. [ids]: the row's cards in order; [loops]: they repeat round and round.
 * Returns the list index of that card ([NO_CARD]: none), for [cardFocus].
 */
@Composable
internal fun rememberReturnCard(listState: LazyListState, spot: ShelfSpot, ids: List<String>, loops: Boolean): Int {
    val wanted = remember(listState) { spot.openedId ?: spot.focusedId.takeIf { spot.hasFocus } }
    var card by remember(listState) { mutableIntStateOf(NO_CARD) }
    LaunchedEffect(listState) {
        val id = wanted ?: return@LaunchedEffect
        val index = ids.indexOf(id)
        if (index < 0) return@LaunchedEffect
        withFrameNanos { } // the list's first layout
        card = if (!loops) {
            index
        } else {
            // The copy of it that's on screen, else the one in the round showing.
            listState.layoutInfo.visibleItemsInfo.firstOrNull { item -> item.offset >= 0 && ids[item.index % ids.size] == id }?.index
                ?: (listState.firstVisibleItemIndex - listState.firstVisibleItemIndex % ids.size + index)
        }
        listState.showItem(card)
        spot.requester.requestWhenReady()
        // Entering the row, focusRestorer may have gone to the old position instead: ask again.
        spot.requester.requestFocus()
        spot.openedId = null
    }
    return card
}
