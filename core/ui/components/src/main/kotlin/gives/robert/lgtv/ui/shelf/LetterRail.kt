package gives.robert.lgtv.ui.shelf

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.tv.material3.ClickableSurfaceDefaults
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Surface
import androidx.tv.material3.Text
import gives.robert.lgtv.ui.glass.onBackgroundColor

// The A–Z rail on the right of a long A–Z list: '#' then A to Z, always all of them. OK on one
// jumps the list to where that letter starts.

private val SpotWidth = 24.dp
private val SpotHeight = 16.dp
private val SpotShape = RoundedCornerShape(4.dp)

/** How faint a letter no title starts with is (it still jumps, to the next letter that has some). */
private const val EMPTY_LETTER_ALPHA = 0.35f

/** Every spot in [letters], top to bottom. OK on one calls [onJump] with the list index it starts at. */
@Composable
fun LetterRail(letters: LetterIndex, onJump: (Int) -> Unit, modifier: Modifier = Modifier) {
    val textColor = onBackgroundColor()
    Column(
        modifier = modifier.fillMaxHeight(),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        letters.forEach { (letter, start) -> RailSpot(letter, start, textColor, onJump) }
    }
}

/** One letter: white when focused, faint when no title starts with it. */
@Composable
private fun RailSpot(letter: Char, start: LetterStart, textColor: Color, onJump: (Int) -> Unit) {
    Surface(
        onClick = { onJump(start.index) },
        modifier = Modifier.size(width = SpotWidth, height = SpotHeight),
        shape = ClickableSurfaceDefaults.shape(SpotShape),
        scale = ClickableSurfaceDefaults.scale(focusedScale = 1.3f),
        colors = ClickableSurfaceDefaults.colors(
            containerColor = Color.Transparent,
            contentColor = if (start.hasItems) textColor else textColor.copy(alpha = EMPTY_LETTER_ALPHA),
            focusedContainerColor = Color.White,
            focusedContentColor = Color.Black,
        ),
    ) {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Text(letter.toString(), style = MaterialTheme.typography.labelSmall)
        }
    }
}
