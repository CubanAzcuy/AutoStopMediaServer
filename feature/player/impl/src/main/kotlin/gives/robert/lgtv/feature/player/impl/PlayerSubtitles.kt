package gives.robert.lgtv.feature.player.impl

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.layout
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.Player
import androidx.media3.common.text.Cue
import androidx.media3.common.text.CueGroup
import androidx.tv.material3.Text
import kotlin.math.roundToInt

// The subtitles over the video. The video is a bare SurfaceView (for HDR), which draws no text, so
// the player's cues are drawn here: text (SRT, ASS, WebVTT) as outlined white text at the bottom,
// pictures (PGS, DVD, DVB) where the file places them.

private val SubtitleStyle = TextStyle(fontSize = 30.sp, lineHeight = 38.sp, textAlign = TextAlign.Center)

/** Thickness of the black outline round the letters, so they read on any picture. */
private const val OUTLINE_WIDTH = 6f

/** Whatever [player] is showing as subtitles right now, over the whole screen. */
@Composable
fun PlayerSubtitles(player: Player, modifier: Modifier = Modifier) {
    var cues by remember(player) { mutableStateOf(player.currentCues.cues) }
    DisposableEffect(player) {
        val listener = object : Player.Listener {
            override fun onCues(cueGroup: CueGroup) {
                cues = cueGroup.cues
            }
        }
        player.addListener(listener)
        onDispose { player.removeListener(listener) }
    }
    if (cues.isEmpty()) return
    Box(modifier) {
        cues.forEach { cue -> cue.bitmap?.let { PictureCue(cue) } }
        val text = cues.mapNotNull { cue -> cue.text?.toString()?.takeIf { it.isNotBlank() } }.joinToString("\n")
        if (text.isNotEmpty()) {
            OutlinedText(text, Modifier.align(Alignment.BottomCenter).padding(start = 96.dp, end = 96.dp, bottom = 56.dp))
        }
    }
}

/** White text with a black outline: the outline drawn first, the text on top. */
@Composable
private fun OutlinedText(text: String, modifier: Modifier = Modifier) {
    Box(modifier) {
        Text(text, style = SubtitleStyle.copy(color = Color.Black, drawStyle = Stroke(width = OUTLINE_WIDTH, join = StrokeJoin.Round)))
        Text(text, style = SubtitleStyle.copy(color = Color.White))
    }
}

/**
 * A picture subtitle, placed and sized as the file says: [Cue.position] / [Cue.line] are where
 * its top-left goes, [Cue.size] / [Cue.bitmapHeight] its size, all as fractions of the screen.
 */
@Composable
private fun PictureCue(cue: Cue) {
    val bitmap = remember(cue) { cue.bitmap?.asImageBitmap() } ?: return
    Image(
        bitmap,
        contentDescription = null,
        contentScale = ContentScale.FillBounds,
        modifier = Modifier.layout { measurable, screen ->
            val widthFraction = cue.size.takeIf { it != Cue.DIMEN_UNSET } ?: 0.5f
            val heightFraction = cue.bitmapHeight.takeIf { it != Cue.DIMEN_UNSET }
                ?: (widthFraction * bitmap.height / bitmap.width * screen.maxWidth / screen.maxHeight)
            val left = cue.position.takeIf { it != Cue.DIMEN_UNSET } ?: ((1f - widthFraction) / 2f)
            val top = cue.line.takeIf { it != Cue.DIMEN_UNSET && cue.lineType == Cue.LINE_TYPE_FRACTION } ?: (0.9f - heightFraction)
            val picture = measurable.measure(
                Constraints.fixed(
                    (screen.maxWidth * widthFraction).roundToInt().coerceIn(0, screen.maxWidth),
                    (screen.maxHeight * heightFraction).roundToInt().coerceIn(0, screen.maxHeight),
                ),
            )
            layout(screen.maxWidth, screen.maxHeight) {
                picture.place((left * screen.maxWidth).toInt(), (top * screen.maxHeight).toInt())
            }
        },
    )
}
