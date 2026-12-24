package gives.robert.lgtv.feature.start.impl

import android.view.KeyEvent
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.nativeKeyCode
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeInput
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.ui.glass.FullScreenGlass
import gives.robert.lgtv.ui.glass.GeometricBackground
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import gives.robert.lgtv.ui.loading.Language
import gives.robert.lgtv.ui.loading.LoadingPhrases

/** How wide the model download's progress bar is. */
private val DownloadBarWidth = 520.dp

/** Every log line's height: fixed, so typing, the highlight and the cursor never move anything. */
private val LineHeight = 28.dp

/** The cursor block: about one monospace character. */
private val CursorWidth = 11.dp
private val CursorHeight = 20.dp

private const val CURSOR_BLINK_MS = 450

/** The typed line's text, on its white bar. */
private val HighlightInk = Color(0xFF3A1F86)

/**
 * The start screen: the boot log over the blurred generated background. Presentational only:
 * [StartPresenter] drives the typing and decides where to go next. OK is [StartEvent.Skip].
 */
@Composable
fun StartScreen(screen: Screen<StartState, StartEvent>) {
    val state = screen.state
    val focus = remember { FocusRequester() }
    SideEffect(Unit) { runCatching { focus.requestFocus() } }

    Box(Modifier.fillMaxSize().focusRequester(focus).onOkPressed { screen.eventSink(StartEvent.Skip) }.focusable()) {
        BootScreen(lines = state.lines, done = state.done, typed = state.typed, download = state.download)
    }
}

/** Calls [onOk] when OK (centre or Enter) is released. */
private fun Modifier.onOkPressed(onOk: () -> Unit): Modifier = onKeyEvent { event ->
    val ok = event.key.nativeKeyCode == KeyEvent.KEYCODE_DPAD_CENTER || event.key.nativeKeyCode == KeyEvent.KEYCODE_ENTER
    if (ok && event.type == KeyEventType.KeyUp) onOk()
    ok
}

/**
 * What the start screen draws, given how far the log has got: [done] lines typed, plus [typed]
 * characters of the next one (shown in the highlight bar with a blinking cursor).
 */
@Composable
internal fun BootScreen(lines: List<String>, done: Int, typed: Int, download: DownloadProgress? = null) {
    GeometricBackground { hazeState ->
        val input = remember(hazeState) { HazeInput.Sources(hazeState) }
        // The background, blurred: one glass layer over the whole screen.
        FullScreenGlass(input, blurRadius = 10.dp, tint = LocalGlassColors.current.tint(0.06f)) {
            // Centred vertically on the left. Every line takes its space from the start (lines not
            // reached yet are invisible), so the block stays put while the lines fill in top to bottom.
            Column(
                modifier = Modifier.align(Alignment.CenterStart).padding(start = 96.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                lines.forEachIndexed { index, line ->
                    when {
                        index < done -> BootLine(line, highlighted = false)
                        index == done && done < lines.size -> BootLine(line.take(typed), highlighted = true, cursor = true)
                        else -> BootLine(line, highlighted = false, modifier = Modifier.alpha(0f))
                    }
                }
                download?.let { progress -> DownloadLines(progress) }
            }
        }
    }
}

/** The model's download under the log: its line, a bar, and the hint. */
@Composable
private fun DownloadLines(progress: DownloadProgress) {
    Column(Modifier.padding(top = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        BootLine(progress.label, highlighted = false)
        Box(Modifier.padding(horizontal = 6.dp).width(DownloadBarWidth).height(6.dp).background(Color.White.copy(alpha = 0.25f))) {
            Box(Modifier.width(DownloadBarWidth * progress.fraction).height(6.dp).background(Color.White))
        }
        BootLine(progress.hint, highlighted = false, modifier = Modifier.alpha(0.7f))
    }
}

private val BootStyle = TextStyle(
    fontFamily = FontFamily.Monospace,
    fontWeight = FontWeight.Bold,
    fontSize = 18.sp,
    letterSpacing = 1.sp,
)

/**
 * One log line, always [LineHeight] tall, so nothing moves as lines fill in. The line being typed
 * is drawn inverted (purple text on a white bar) with a blinking block cursor: drawn, not a
 * character (the monospace font has no "█", and the fallback font's taller line made the block
 * jump on every blink), and only its alpha changes, in the draw phase.
 */
@Composable
private fun BootLine(text: String, highlighted: Boolean, cursor: Boolean = false, modifier: Modifier = Modifier) {
    val ink = if (highlighted) HighlightInk else Color.White
    Row(
        modifier = modifier
            .height(LineHeight)
            .then(if (highlighted) Modifier.background(Color.White) else Modifier)
            .padding(horizontal = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(text, style = BootStyle, color = ink, maxLines = 1, softWrap = false)
        if (cursor) BlinkingCursor(ink)
    }
}

/** A block the size of a character, on and off every [CURSOR_BLINK_MS]. */
@Composable
private fun BlinkingCursor(color: Color) {
    val blink = rememberInfiniteTransition(label = "BootCursor").animateFloat(
        initialValue = 1f,
        targetValue = 0f,
        animationSpec = infiniteRepeatable(tween(CURSOR_BLINK_MS), RepeatMode.Reverse),
        label = "BootCursorBlink",
    )
    Box(
        Modifier
            .size(width = CursorWidth, height = CursorHeight)
            .graphicsLayer { alpha = if (blink.value > 0.5f) 1f else 0f }
            .background(color),
    )
}

/**
 * The boot log's lines: the shared loading phrases ([LoadingPhrases], in English), written as
 * terminal lines, a different six each launch, then a fixed last line.
 */
internal object BootLines {
    const val LAST = "// READY."

    fun pick(phrases: LoadingPhrases = DefaultLoadingPhrases(), count: Int = 6): List<String> =
        phrases.phrases(Language.English).shuffled().take(count).map { "// ${it.uppercase()}..." } + LAST
}
