package gives.robert.lgtv.ui.glass

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.HazeState

data class Toggle(
    val label: String,
    val key: Int, //also gives order
    val selected: Boolean,
)

@Composable
fun ToggleGroup(
    toggles: List<Toggle>,
    hazeState: HazeState, // Passed from host screen container
    onClick: (Toggle) -> Unit,
    modifier: Modifier = Modifier,
    /** Focus the selected tab as the group appears. Only for a group that's the first thing to focus. */
    requestInitialFocus: Boolean = false,
) {
    val hazeInput = remember(hazeState) { HazeInput.Sources(hazeState) }
    // One requester per tab, always attached. Adding or removing a requester on selection
    // re-attaches the tab's focus node, which moved focus one tab along.
    val requesters = remember(toggles.size) { List(toggles.size) { FocusRequester() } }
    val selectedIndex = toggles.indexOfFirst { it.selected }.coerceAtLeast(0)
    // The tray sits slightly smaller while focus is elsewhere, and grows when focus enters it.
    var groupFocused by remember { mutableStateOf(false) }
    val trayScale by animateFloatAsState(
        targetValue = if (groupFocused) 1f else 0.94f,
        animationSpec = tween(220),
        label = "TrayScale",
    )
    SideEffect(Unit) {
        if (requestInitialFocus) runCatching { requesters[selectedIndex].requestFocus() }
    }
    val barShape = RoundedCornerShape(32.dp)
    val dark = backgroundIsDark()
    val glassColors = LocalGlassColors.current
    val barGlass: Modifier = Modifier.hazeGlass(
        input = hazeInput,
        style = GlassStyle.regular.then {
            shape(barShape)
            tint(glassColors.tint(if (dark) 0.26f else 0.46f))
            blurRadius(4.dp)
            border(1.dp, Color.White.copy(alpha = 0.15f))
        },
    )

    Row(
        modifier = modifier
            .graphicsLayer {
                scaleX = trayScale
                scaleY = trayScale
            }
            .padding(horizontal = 16.dp, vertical = 4.dp)
            .shadow(elevation = 3.dp, shape = barShape, clip = false, ambientColor = Color.Black.copy(alpha = 0.3f), spotColor = Color.Black.copy(alpha = 0.3f))
            .height(IntrinsicSize.Min)
            .hazeGlassContainer()
            .then(barGlass)
            // Entering the tray from outside always lands on the selected tab.
            .focusProperties { onEnter = { runCatching { requesters[selectedIndex].requestFocus() } } }
            .focusGroup()
            .onFocusChanged { groupFocused = it.hasFocus }
            .padding(horizontal = 1.dp, vertical = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically
    ) {
        toggles.forEachIndexed { index, toggle ->
            ToggleItem(
                toggle = toggle,
                hazeInput = hazeInput,
                focusRequester = requesters[index],
                onClick = { onClick(toggle) },
            )
        }
    }
}

@Composable
private fun ToggleItem(
    toggle: Toggle,
    hazeInput: HazeInput,
    focusRequester: FocusRequester,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val isSelected = toggle.selected
    val scheme = LocalGlassColors.current
    var focused by remember { mutableStateOf(false) }

    val lift by animateFloatAsState(
        targetValue = if (focused) 1.03f else 1f,
        label = "ToggleLift-${toggle.label}",
    )
    val pillShape = GlassPillShape

    Box(
        modifier = modifier
            .padding(horizontal = 4.dp)
            .graphicsLayer {
                scaleX = lift
                scaleY = lift
            }
            .semantics { selected = isSelected }
            .testTag(toggle.label)
            .clip(pillShape)
            .focusRequester(focusRequester)
            .onFocusChanged { state -> focused = state.isFocused }
            // clickable is the tab's only focus target.
            .clickable { onClick() }
            .glassPill(hazeInput, selected = isSelected, focused = focused, shape = pillShape)
            .fillMaxHeight()
            .padding(horizontal = 22.dp, vertical = 8.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = toggle.label,
            // Buttons style; the selected tab steps up to Bold.
            style = MaterialTheme.typography.labelLarge.let { if (isSelected) it.copy(fontWeight = FontWeight.Bold) else it },
            color = if (isSelected || focused) scheme.onGlass else scheme.onGlass.copy(alpha = 0.6f),
        )
    }
}
