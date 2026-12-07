package gives.robert.lgtv.ui.glass

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.layout.layout
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.chrisbanes.haze.HazeState

private const val SEARCH_TAB_KEY = Int.MIN_VALUE

/**
 * State for [TabTray]: whether search is showing, and the query. Hoisted so the screen can close search on BACK:
 *
 * ```
 * val tray = rememberTabTrayState()
 * BackHandler(tray.isSearchActive) { tray.closeSearch() }
 * ```
 */
@Stable
class TabTrayState(searchActive: Boolean = false, query: String = "") {
    companion object {
        val Saver: Saver<TabTrayState, Any> = Saver(
            save = { listOf(it.isSearchActive, it.query) },
            restore = { saved -> (saved as List<*>).let { values -> TabTrayState(values[0] as Boolean, values[1] as String) } },
        )
    }

    /** True while the search field is shown in place of the tabs. */
    var isSearchActive: Boolean by mutableStateOf(searchActive)
        private set

    /** The search text. Voice results land here too. */
    var query: String by mutableStateOf(query)

    /** True while focus is anywhere in the tray (a tab, or the search field). */
    var hasFocus: Boolean by mutableStateOf(false)
        internal set

    internal val focusRequester = FocusRequester()

    fun openSearch() {
        isSearchActive = true
    }

    fun closeSearch() {
        isSearchActive = false
    }

    /**
     * Moves focus to the tray, landing on the selected tab. E.g. BACK from the content goes to the bar:
     * `BackHandler(enabled = !tray.hasFocus) { tray.requestFocus() }`.
     */
    fun requestFocus() {
        // Throws if the tray isn't on screen yet; then there's nothing to move to.
        runCatching { focusRequester.requestFocus() }
    }
}

@Composable
fun rememberTabTrayState(): TabTrayState = rememberSaveable(saver = TabTrayState.Saver) { TabTrayState() }

/** Which end of the [TabTray] the Search tab sits at; the search field wipes in from that side. */
enum class SearchPosition { Start, End }

/**
 * The glass tab tray with a Search tab at one end ([searchPosition]). Choosing Search wipes the
 * search field across the tray from that side; closing wipes it back. The tray keeps its size the
 * whole time: the field fills exactly the space the tabs took.
 *
 * [tabs] are the content tabs only. The Search tab is added here. [onSearchActiveChange] says when
 * the search field opens (Search picked) or closes (focus left it while empty), so the screen can
 * follow, e.g. by showing search results under the bar. [onQueryChange] fires as the text changes
 * (typing or voice); [onSearch] when it's submitted.
 */
@Composable
fun TabTray(
    tabs: List<Toggle>,
    onTabSelected: (Toggle) -> Unit,
    hazeState: HazeState,
    modifier: Modifier = Modifier,
    state: TabTrayState = rememberTabTrayState(),
    searchPosition: SearchPosition = SearchPosition.Start,
    onSearchActiveChange: (Boolean) -> Unit = {},
    onQueryChange: (String) -> Unit = {},
    onSearch: (String) -> Unit = {},
    // What was said into the mic, once they stop: a description, so it gets its own callback.
    onVoiceSearch: (String) -> Unit = onSearch,
) {
    val atEnd = searchPosition == SearchPosition.End
    val allTabs = remember(tabs, atEnd) {
        val search = Toggle(label = "Search", key = SEARCH_TAB_KEY, selected = false)
        if (atEnd) tabs + search else listOf(search) + tabs
    }
    val setQuery: (String) -> Unit = { text ->
        state.query = text
        onQueryChange(text)
    }
    // Voice listens in-app: words land in the query as they're recognised (watch state.query to
    // search live), and the final text is submitted. The field glows red while listening.
    val voice = rememberVoiceInput(
        onPartial = { heard -> setQuery(heard) },
        onResult = { spoken ->
            setQuery(spoken)
            onVoiceSearch(spoken)
        },
    )
    // The mic toggles: press again to stop early and keep what was heard.
    val onMic: () -> Unit = { if (voice.isListening) voice.stop() else voice.start() }
    val listening = voice.isListening

    // Kept as State and read only while drawing (the clip edges); composition reads just the two flags
    // below, which change at the start and end of the wipe rather than on every frame.
    val wipe = animateFloatAsState(
        targetValue = if (state.isSearchActive) 1f else 0f,
        animationSpec = tween(420, easing = FastOutSlowInEasing),
        label = "TraySearchWipe",
    )
    val showTabs by remember { derivedStateOf { wipe.value < 1f } }
    val showSearch by remember { derivedStateOf { wipe.value > 0f } }
    // The tray's size while the tabs show, held during layout (not in state) so the area stays the
    // same once only the search field remains. The search field fills it.
    val held = remember { IntArray(2) }
    Box(
        modifier = modifier
            // The tray as one focus group: requestFocus() enters it, and ToggleGroup's onEnter
            // puts focus on the selected tab. hasFocus is true while anything inside has focus.
            .focusRequester(state.focusRequester)
            .onFocusChanged { state.hasFocus = it.hasFocus }
            .focusGroup()
            .layout { measurable, constraints ->
            val tabs = showTabs
            val placeable = measurable.measure(
                if (tabs) {
                    constraints
                } else {
                    constraints.copy(
                        minWidth = held[0].coerceIn(constraints.minWidth, constraints.maxWidth),
                        minHeight = held[1].coerceIn(constraints.minHeight, constraints.maxHeight),
                    )
                },
            )
            if (tabs) {
                held[0] = placeable.width
                held[1] = placeable.height
            }
            layout(placeable.width, placeable.height) { placeable.place(0, 0) }
        },
        contentAlignment = Alignment.CenterStart,
    ) {
        if (showTabs) {
            Box(
                Modifier
                    // The tabs show only on the far side of the wipe edge (it moves away from Search's end).
                    .drawWithContent {
                        val edge = size.width * wipe.value
                        if (atEnd) clipRect(right = size.width - edge) { this@drawWithContent.drawContent() }
                        else clipRect(left = edge) { this@drawWithContent.drawContent() }
                    },
            ) {
                ToggleGroup(
                    toggles = allTabs,
                    onClick = { toggle ->
                        if (toggle.key == SEARCH_TAB_KEY) {
                            state.openSearch()
                            onSearchActiveChange(true)
                        } else {
                            onTabSelected(toggle)
                        }
                    },
                    hazeState = hazeState,
                )
            }
        }
        if (showSearch) {
            Box(
                Modifier
                    .matchParentSize()
                    // The search field shows only on Search's side of the wipe edge. Only that edge is
                    // clipped, and only while wiping: once open, nothing is, so the voice glow spills
                    // past every side (it was cut off along the far edge).
                    .drawWithContent {
                        val bleed = size.height
                        val edge = size.width * wipe.value
                        val open = wipe.value >= 1f
                        if (atEnd) {
                            val left = if (open) -bleed else size.width - edge
                            clipRect(left = left, top = -bleed, right = size.width + bleed, bottom = size.height + bleed) {
                                this@drawWithContent.drawContent()
                            }
                        } else {
                            val right = if (open) size.width + bleed else edge
                            clipRect(left = -bleed, top = -bleed, right = right, bottom = size.height + bleed) {
                                this@drawWithContent.drawContent()
                            }
                        }
                    },
                contentAlignment = Alignment.CenterStart,
            ) {
                GlassSearchField(
                    hazeState = hazeState,
                    query = state.query,
                    onQueryChange = setQuery,
                    onSubmit = onSearch,
                    onVoiceClick = onMic,
                    listening = listening,
                    startExpanded = true,
                    onClose = {
                        state.closeSearch()
                        onSearchActiveChange(false)
                    },
                    // Same size as the tray's glass bar: the tray's area minus the padding ToggleGroup
                    // puts around the bar (16dp each side, 4dp top and bottom). The field fills it.
                    expandedWidth = Dp.Unspecified,
                    height = Dp.Unspecified,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp),
                )
            }
        }
    }
}
