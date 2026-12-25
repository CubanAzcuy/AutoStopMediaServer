package gives.robert.lgtv.ui.shelf

import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch

/** Space after the letter rail, to the screen's right edge. */
private val RailEndGap = 24.dp

/**
 * A whole A–Z collection (Movies, Shows): the [VhsGrid] of [items], with the [LetterRail] on its
 * right. A letter jumps straight to where it starts in [letters] (no animation).
 */
@Composable
fun VhsWall(items: List<InteractiveMediaItem>, letters: LetterIndex, modifier: Modifier = Modifier) {
    val gridState = rememberLazyGridState()
    val scope = rememberCoroutineScope()
    val onJump: (Int) -> Unit = remember(items, gridState, scope) {
        // [letters] counts every item; the grid shows each title once.
        { index -> scope.launch { gridState.scrollToItem(items.take(index).oncePerTitle().size) } }
    }
    Row(modifier) {
        VhsGrid(items, Modifier.weight(1f).fillMaxHeight(), gridState)
        LetterRail(letters, onJump, Modifier.padding(end = RailEndGap))
    }
}
