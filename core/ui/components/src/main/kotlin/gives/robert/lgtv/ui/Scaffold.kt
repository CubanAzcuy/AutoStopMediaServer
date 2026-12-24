package gives.robert.lgtv.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.SubcomposeLayout
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.ProvideTextStyle
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.ui.glass.CircleGlassButton
import gives.robert.lgtv.ui.glass.GearIcon

/*
 * Scaffold and top app bars with the same names and shape as phone Material 3
 * (androidx.compose.material3), which TV Material 3 doesn't have. Differences for TV:
 * - The bar sits inside the TV-safe area ([TvSafeArea]); there are no window insets or scroll behaviours.
 * - The bar is [TopAppBarDefaults.Height] tall, the toggle group's full height, so tabs fit in it.
 * - It draws nothing behind itself: the page's glass background shows through.
 *
 * ```
 * GeometricBackground { hazeState ->
 *     Scaffold(
 *         topBar = {
 *             TopAppBar(
 *                 title = { Text("Choose a server") },
 *                 actions = { SettingsAction(hazeState, onClick = { eventSink(Event.SettingsClicked) }) },
 *             )
 *         },
 *     ) { padding ->
 *         Column(Modifier.fillMaxSize().padding(padding)) { … }
 *     }
 * }
 * ```
 */

/** The TV overscan-safe margins: keep content and controls inside these. */
object TvSafeArea {
    val Top: Dp = 27.dp
    val Bottom: Dp = 27.dp
    val Horizontal: Dp = 48.dp
}

object TopAppBarDefaults {
    /** The bar's own height, under [TvSafeArea.Top]. Matches ToggleGroup (44dp glass + 4dp padding each side). */
    val Height: Dp = 52.dp

    /** Space between the bar's actions. */
    val ActionSpacing: Dp = 12.dp

    /** Space above the bar: half the TV-safe top margin (the full margin was too much on screen). */
    val TopPadding: Dp = 14.dp

    /** Space between the bar and the content under it (part of the Scaffold's top padding). */
    val ContentGap: Dp = 12.dp
}

/**
 * Lays out [topBar] over [content], like phone Material 3's Scaffold.
 *
 * [content] fills the whole screen and gets the [PaddingValues] that keep it clear of the bar and
 * inside the TV-safe area; apply them (`Modifier.padding(padding)`), or ignore the top one to let
 * a list scroll under the glass bar. With no top bar, the padding is just the safe area.
 */
@Composable
fun Scaffold(
    modifier: Modifier = Modifier,
    topBar: @Composable () -> Unit = {},
    content: @Composable (PaddingValues) -> Unit,
) {
    SubcomposeLayout(modifier) { constraints ->
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val bar = subcompose(ScaffoldSlot.TopBar, topBar).map { it.measure(loose) }
        val barHeight = bar.maxOfOrNull { it.height } ?: 0

        val padding = PaddingValues(
            start = TvSafeArea.Horizontal,
            end = TvSafeArea.Horizontal,
            // Clear of the bar, plus a gap so content doesn't butt against it.
            top = if (barHeight > 0) barHeight.toDp() + TopAppBarDefaults.ContentGap else TvSafeArea.Top,
            bottom = TvSafeArea.Bottom,
        )
        val body = subcompose(ScaffoldSlot.Content) { content(padding) }.map { it.measure(constraints) }

        val width = if (constraints.hasBoundedWidth) constraints.maxWidth else body.maxOfOrNull { it.width } ?: 0
        val height = if (constraints.hasBoundedHeight) constraints.maxHeight else body.maxOfOrNull { it.height } ?: 0
        layout(width, height) {
            body.forEach { it.place(0, 0) }
            bar.forEach { it.place(0, 0) } // Drawn last, so it's above the content.
        }
    }
}

private enum class ScaffoldSlot { TopBar, Content }

/**
 * A top bar with three optional slots: [title] at the start (after an optional [navigationIcon]),
 * [center] in the middle, and [actions] at the end. All default to empty, so use only what the
 * screen needs: `TopAppBar(actions = { SettingsAction(…) })` is just the gear. It already sits
 * inside the TV-safe area. [title] and [center] get the subtitle text style; both take any content.
 */
@Composable
fun TopAppBar(
    modifier: Modifier = Modifier,
    title: @Composable () -> Unit = {},
    center: @Composable () -> Unit = {},
    navigationIcon: @Composable () -> Unit = {},
    actions: @Composable RowScope.() -> Unit = {},
) {
    BarFrame(modifier) {
        Row(
            modifier = Modifier.align(Alignment.CenterStart),
            horizontalArrangement = Arrangement.spacedBy(16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            navigationIcon()
            ProvideTextStyle(MaterialTheme.typography.titleLarge) { title() }
        }
        Box(Modifier.align(Alignment.Center)) {
            ProvideTextStyle(MaterialTheme.typography.titleLarge) { center() }
        }
        Actions(actions)
    }
}

/**
 * A top bar with [center] in the middle (any content, e.g. the main tabs) and [actions] at the
 * end, like phone Material 3's CenterAlignedTopAppBar. Every slot defaults to empty.
 */
@Composable
fun CenterAlignedTopAppBar(
    modifier: Modifier = Modifier,
    center: @Composable () -> Unit = {},
    navigationIcon: @Composable () -> Unit = {},
    actions: @Composable RowScope.() -> Unit = {},
) {
    BarFrame(modifier) {
        Box(Modifier.align(Alignment.CenterStart)) { navigationIcon() }
        Box(Modifier.align(Alignment.Center)) {
            ProvideTextStyle(MaterialTheme.typography.titleLarge) { center() }
        }
        Actions(actions)
    }
}

/** The settings gear for a bar's actions. Shows "Settings" beside it when focused. */
@Composable
fun SettingsAction(hazeState: HazeState, onClick: () -> Unit, modifier: Modifier = Modifier) {
    CircleGlassButton(
        label = "Settings",
        hazeState = hazeState,
        onClick = onClick,
        labelBeforeIcon = true,
        modifier = modifier,
    ) { GearIcon() }
}

@Composable
private fun BarFrame(modifier: Modifier, content: @Composable androidx.compose.foundation.layout.BoxScope.() -> Unit) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .padding(top = TopAppBarDefaults.TopPadding, start = TvSafeArea.Horizontal, end = TvSafeArea.Horizontal)
            .height(TopAppBarDefaults.Height),
        content = content,
    )
}

@Composable
private fun androidx.compose.foundation.layout.BoxScope.Actions(actions: @Composable RowScope.() -> Unit) {
    Row(
        modifier = Modifier.align(Alignment.CenterEnd),
        horizontalArrangement = Arrangement.spacedBy(TopAppBarDefaults.ActionSpacing),
        verticalAlignment = Alignment.CenterVertically,
        content = actions,
    )
}
