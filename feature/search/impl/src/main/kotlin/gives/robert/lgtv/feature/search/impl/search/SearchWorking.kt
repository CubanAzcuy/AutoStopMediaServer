package gives.robert.lgtv.feature.search.impl.search

import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import gives.robert.lgtv.ui.glass.onBackgroundColor
import kotlin.math.abs

// Search's own working view: where the results will appear, three dots breathing in turn and what
// it's doing ("Searching for “dune”…"). Small and in place, not a full loading board.

private val DotSize = 10.dp

/** How long one dot takes to brighten, and how far apart the three start. */
private const val DOT_PULSE_MS = 500
private const val DOT_STAGGER = 0.33f

/** [text] after three breathing dots. */
@Composable
internal fun SearchWorking(text: String, modifier: Modifier = Modifier) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
        BreathingDots()
        Text(text, style = MaterialTheme.typography.titleMedium, color = onBackgroundColor())
    }
}

/** Three dots brightening one after another; the animation is read only while drawing. */
@Composable
private fun BreathingDots() {
    val color = onBackgroundColor()
    val phase = rememberInfiniteTransition(label = "SearchWorking").animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(DOT_PULSE_MS * 3), RepeatMode.Restart),
        label = "SearchWorkingPhase",
    )
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        repeat(3) { index ->
            Box(
                Modifier
                    .size(DotSize)
                    .graphicsLayer {
                        // Each dot's own place in the cycle: bright at its turn, dim the rest.
                        val local = (phase.value - index * DOT_STAGGER + 1f) % 1f
                        alpha = 0.25f + 0.75f * (1f - abs(local * 2f - 1f))
                    }
                    .background(color, CircleShape),
            )
        }
    }
}
