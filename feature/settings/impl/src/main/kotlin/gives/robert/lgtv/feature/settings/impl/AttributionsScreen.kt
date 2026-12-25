package gives.robert.lgtv.feature.settings.impl

import android.view.KeyEvent
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.animateScrollBy
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.nativeKeyCode
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.ui.LoadingMessage
import gives.robert.lgtv.ui.Scaffold
import gives.robert.lgtv.ui.ScreenLoading
import gives.robert.lgtv.ui.TopAppBar
import gives.robert.lgtv.ui.glass.GeometricBackground
import gives.robert.lgtv.ui.glass.GlassStyle
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.glass.Toggle
import gives.robert.lgtv.ui.glass.ToggleGroup
import gives.robert.lgtv.ui.glass.backgroundIsDark
import gives.robert.lgtv.ui.glass.glassPill
import gives.robert.lgtv.ui.glass.hazeGlass
import kotlinx.coroutines.launch

/** How far one UP/DOWN press scrolls the license text. */
private const val SCROLL_STEP_PX = 320f

/**
 * Two tabs, Art and Open source. Each is a list on the left and the focused entry's license or
 * attribution text on the right.
 *
 * D-pad: UP/DOWN moves through the list and the right pane follows. OK (or RIGHT) moves into the
 * text, where UP/DOWN scroll it. LEFT goes back to the list.
 *
 * [openSource] is null while the library list is still loading; [loading] is the board shown on its tab meanwhile.
 */
@Composable
fun AttributionsScreen(art: List<Credit>, openSource: List<Credit>?, loading: LoadingMessage? = null) {
    var tab by rememberSaveable { mutableIntStateOf(0) }
    val credits = if (tab == 0) art else openSource.orEmpty()
    val tabs = listOf("Art (${art.size})", if (openSource == null) "Open source" else "Open source (${openSource.size})")

    GeometricBackground { hazeState ->
        Scaffold(topBar = { TopAppBar(title = { Text("Attributions") }) }) { padding ->
            Column(
                modifier = Modifier.fillMaxSize().padding(padding),
                verticalArrangement = Arrangement.spacedBy(24.dp),
            ) {
                Text(
                    "Art and open-source software used by this app, with their licenses.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = LocalGlassColors.current.onGlass.copy(alpha = 0.75f),
                )
                ToggleGroup(
                    toggles = tabs.mapIndexed { i, label -> Toggle(label, key = i, selected = i == tab) },
                    hazeState = hazeState,
                    onClick = { tab = it.key },
                    requestInitialFocus = true,
                )
                // Keyed on the tab, so switching tabs starts the list and the text at the top.
                androidx.compose.runtime.key(tab) {
                    when {
                        tab == 1 && loading != null -> Box(Modifier.fillMaxSize()) { ScreenLoading(loading, hazeState) }
                        credits.isEmpty() -> Message("Nothing to credit yet.")
                        else -> CreditBrowser(credits, hazeState)
                    }
                }
            }
        }
    }
}

@Composable
private fun Message(text: String) {
    Text(text, style = MaterialTheme.typography.bodyLarge, color = LocalGlassColors.current.onGlass)
}

/** The list of [credits] and, beside it, the text for the one focused last. */
@Composable
private fun CreditBrowser(credits: List<Credit>, hazeState: HazeState) {
    val input = remember(hazeState) { HazeInput.Sources(hazeState) }
    val scheme = LocalGlassColors.current
    val dark = backgroundIsDark()
    val glassColors = LocalGlassColors.current
    var current by remember { mutableIntStateOf(0) }
    val listState = rememberLazyListState()
    val textScroll = rememberScrollState()
    val textRequester = remember { FocusRequester() }
    val scope = rememberCoroutineScope()
    var textFocused by remember { mutableStateOf(false) }

    // A new entry's text starts at its top.
    LaunchedEffect(current) { textScroll.scrollTo(0) }

    // One key per credit that doesn't depend on its position: its name, plus a count for repeats
    // (LazyColumn needs keys to be unique). Worked out once per list.
    val keys = remember(credits) {
        val seen = HashMap<String, Int>()
        credits.map { credit ->
            val timesSeen = seen.merge(credit.name, 1, Int::plus)!!
            if (timesSeen == 1) credit.name else "${credit.name}#$timesSeen"
        }
    }

    Row(modifier = Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(24.dp)) {
        LazyColumn(
            state = listState,
            modifier = Modifier.width(460.dp).fillMaxHeight(),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            itemsIndexed(
                credits,
                key = { index, _ -> keys[index] },
                contentType = { _, _ -> "credit" },
            ) { index, credit ->
                CreditRow(
                    credit = credit,
                    input = input,
                    selected = index == current,
                    onFocused = { current = index },
                    onClick = { runCatching { textRequester.requestFocus() } },
                )
            }
        }

        val shown = credits[current.coerceIn(credits.indices)]
        val panelShape = RoundedCornerShape(24.dp)
        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxHeight()
                .clip(panelShape)
                .hazeGlass(
                    input = input,
                    style = GlassStyle.regular.then {
                        shape(panelShape)
                        tint(glassColors.tint(if (dark) 0.14f else 0.3f))
                        blurRadius(12.dp)
                        border(1.dp, Color.White.copy(alpha = if (textFocused) 0.55f else 0.2f))
                    },
                )
                .focusRequester(textRequester)
                .onFocusChanged { textFocused = it.isFocused }
                // UP/DOWN scroll the text while it has focus; LEFT is left alone so it returns to the list.
                .onPreviewKeyEvent { event ->
                    if (event.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                    val step = when (event.key.nativeKeyCode) {
                        KeyEvent.KEYCODE_DPAD_DOWN -> SCROLL_STEP_PX
                        KeyEvent.KEYCODE_DPAD_UP -> -SCROLL_STEP_PX
                        else -> return@onPreviewKeyEvent false
                    }
                    scope.launch { textScroll.animateScrollBy(step) }
                    true
                }
                .focusable()
                .padding(28.dp)
                .verticalScroll(textScroll),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(shown.name, style = MaterialTheme.typography.titleLarge, color = scheme.onGlass)
            if (shown.detail.isNotEmpty()) {
                Text(shown.detail, style = MaterialTheme.typography.bodySmall, color = scheme.onGlass.copy(alpha = 0.75f))
            }
            shown.url?.let {
                Text(it, style = MaterialTheme.typography.bodySmall, color = scheme.onGlass.copy(alpha = 0.75f))
            }
            Text(
                shown.notice,
                modifier = Modifier.padding(top = 12.dp),
                style = MaterialTheme.typography.bodyMedium,
                color = scheme.onGlass,
            )
        }
    }
}

@Composable
private fun CreditRow(
    credit: Credit,
    input: HazeInput,
    selected: Boolean,
    onFocused: () -> Unit,
    onClick: () -> Unit,
) {
    val scheme = LocalGlassColors.current
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(14.dp)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .onFocusChanged {
                focused = it.isFocused
                if (it.isFocused) onFocused()
            }
            .clickable(onClick = onClick)
            .glassPill(input, selected = selected, focused = focused, shape = shape)
            .padding(horizontal = 18.dp, vertical = 10.dp),
    ) {
        Text(credit.name, style = MaterialTheme.typography.titleSmall, color = scheme.onGlass, maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (credit.detail.isNotEmpty()) {
            Text(
                credit.detail,
                style = MaterialTheme.typography.bodySmall,
                color = scheme.onGlass.copy(alpha = 0.7f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}
