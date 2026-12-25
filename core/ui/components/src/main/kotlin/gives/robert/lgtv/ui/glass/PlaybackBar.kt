package gives.robert.lgtv.ui.glass

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Icon
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.ui.FocusMap
import gives.robert.lgtv.ui.R

/**
 * The player's buttons, as circle glass buttons: previous chapter, rewind ([onPrevious]),
 * play/pause, fast forward ([onNext]), next chapter. Play/pause is icon only and morphs between
 * play and pause when [isPlaying] changes; the others show their names when focused. Rewind and
 * the chapter buttons only show when given ([onPrevious]: not when rewinding is off;
 * [onPreviousChapter] / [onNextChapter]: e.g. not without chapters).
 *
 * [focusMap] ids: "previous_chapter_button", "rewind_button", "play_pause_button",
 * "fast_forward_button", "next_chapter_button".
 */
@Composable
fun PlaybackBar(
    hazeState: HazeState,
    onPrevious: (() -> Unit)?,
    onPlayPause: () -> Unit,
    onNext: () -> Unit,
    modifier: Modifier = Modifier,
    focusMap: FocusMap = remember { FocusMap() },
    isPlaying: Boolean = false,
    onPreviousChapter: (() -> Unit)? = null,
    onNextChapter: (() -> Unit)? = null,
) {
    // Kept as State and handed to the icon as a lambda: it's read while drawing, so the morph
    // doesn't recompose the bar on every frame.
    val morph = animateFloatAsState(
        targetValue = if (isPlaying) 1f else 0f,
        animationSpec = tween(300),
        label = "PlayPauseMorph",
    )
    Row(
        modifier = modifier,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        onPreviousChapter?.let {
            CircleGlassButton(
                modifier = Modifier.focusRequester(focusMap.get("previous_chapter_button")),
                label = "Previous chapter",
                hazeState = hazeState,
                onClick = it,
            ) { SkipIcon(forward = false) }
        }
        onPrevious?.let {
            CircleGlassButton(
                modifier = Modifier.focusRequester(focusMap.get("rewind_button")),
                label = "Rewind",
                hazeState = hazeState,
                onClick = it,
            ) { BarIcon(R.drawable.ic_rewind) }
        }
        CircleGlassButton(
            modifier = Modifier.focusRequester(focusMap.get("play_pause_button")),
            label = "",
            hazeState = hazeState,
            onClick = onPlayPause
        ) {
            PlayPauseIcon(
                morph = { morph.value })
        }
        CircleGlassButton(
            modifier = Modifier.focusRequester(focusMap.get("fast_forward_button")),
            label = "Fast forward",
            hazeState = hazeState,
            onClick = onNext,
            labelBeforeIcon = true,
        ) { BarIcon(R.drawable.ic_fast_forward) }
        onNextChapter?.let {
            CircleGlassButton(
                modifier = Modifier.focusRequester(focusMap.get("next_chapter_button")),
                label = "Next chapter",
                hazeState = hazeState,
                onClick = it,
                labelBeforeIcon = true,
            ) { SkipIcon(forward = true) }
        }
    }
}

/** A drawable icon at the bar's glyph size, in the glass's text colour. */
@Composable
private fun BarIcon(@DrawableRes id: Int) {
    Icon(painterResource(id), contentDescription = null, tint = LocalGlassColors.current.onGlass, modifier = Modifier.size(20.dp))
}
