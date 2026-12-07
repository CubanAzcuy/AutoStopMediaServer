package gives.robert.lgtv.ui.glass

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.ui.TvPreviewSurface

// Previews for the glass components, each over the app's generated background (glass needs
// something behind it to blur). One seed, so every preview shows the same backdrop.

private const val PreviewSeed = 7

private val previewToggles = listOf(
    Toggle(label = "Home", key = 0, selected = true),
    Toggle(label = "Search", key = 1, selected = false),
    Toggle(label = "Movies", key = 2, selected = false),
    Toggle(label = "Music", key = 3, selected = false),
    Toggle(label = "Shows", key = 4, selected = false),
)

/** The app surface plus the background, handing the glass its [HazeState]. */
@Composable
private fun GlassPreview(content: @Composable BoxScope.(HazeState) -> Unit) {
    TvPreviewSurface {
        GeometricBackground(seed = PreviewSeed) { hazeState ->
            Box(Modifier.fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) { content(hazeState) }
        }
    }
}

@Preview(name = "Background - Geometric", widthDp = 960, heightDp = 540)
@Composable
internal fun GeometricBackgroundPreview() {
    TvPreviewSurface { GeometricBackground(seed = PreviewSeed) {} }
}

@Preview(name = "GlassButton", widthDp = 640, heightDp = 200)
@Composable
internal fun GlassButtonPreview() {
    GlassPreview { hazeState ->
        Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            GlassButton(label = "Play", hazeState = hazeState, onClick = {}, icon = { PlayPauseIcon(morph = 0f) })
            GlassButton(label = "Add server", hazeState = hazeState, onClick = {})
        }
    }
}

@Preview(name = "CircleGlassButton", widthDp = 480, heightDp = 200)
@Composable
internal fun CircleGlassButtonPreview() {
    GlassPreview { hazeState ->
        Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            CircleGlassButton(label = "Search", hazeState = hazeState, onClick = {}, animate = false) { SearchIcon() }
            CircleGlassButton(label = "Settings", hazeState = hazeState, onClick = {}, animate = false) { GearIcon() }
        }
    }
}

@Preview(name = "GlassCard", widthDp = 640, heightDp = 360)
@Composable
internal fun GlassCardPreview() {
    GlassPreview { hazeState ->
        GlassCard(hazeState = hazeState) {
            Text("Glass card")
            Text("Blurs and tints what's behind it.")
        }
    }
}

@Preview(name = "GlassInset", widthDp = 640, heightDp = 360)
@Composable
internal fun GlassInsetPreview() {
    GlassPreview { hazeState ->
        GlassCard(hazeState = hazeState) {
            Box(Modifier.size(width = 280.dp, height = 96.dp).glassInset(), contentAlignment = Alignment.Center) {
                Text("ABC123")
            }
        }
    }
}

@Preview(name = "GlassTextField - states", widthDp = 640, heightDp = 480)
@Composable
internal fun GlassTextFieldPreview() {
    GlassPreview { _ ->
        Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
            GlassTextField(value = "", onValueChange = {}, label = "Server address", placeholder = "192.168.1.20:8096")
            GlassTextField(value = "192.168.0.99:8096", onValueChange = {}, label = "Server address", supportingText = "Jellyfin's address and port")
            GlassTextField(value = "nope", onValueChange = {}, label = "Server address", errorText = "Couldn't reach nope")
            GlassTextField(value = "secret", onValueChange = {}, label = "Password", visualTransformation = PasswordVisualTransformation())
            GlassTextField(value = "Disabled", onValueChange = {}, label = "Disabled", enabled = false)
        }
    }
}

@Preview(name = "GlassSearchField - open", widthDp = 640, heightDp = 200)
@Composable
internal fun GlassSearchFieldPreview() {
    GlassPreview { hazeState ->
        GlassSearchField(hazeState = hazeState, query = "Blade Runner", onQueryChange = {}, startExpanded = true)
    }
}

@Preview(name = "GlassSearchField - listening", widthDp = 640, heightDp = 200)
@Composable
internal fun GlassSearchFieldListeningPreview() {
    GlassPreview { hazeState ->
        GlassSearchField(hazeState = hazeState, query = "", onQueryChange = {}, startExpanded = true, listening = true)
    }
}

@Preview(name = "GlassSlider", widthDp = 640, heightDp = 200)
@Composable
internal fun GlassSliderPreview() {
    GlassPreview { hazeState ->
        var value by remember { mutableFloatStateOf(40f) }
        GlassSlider(value = value, onValueChange = { value = it }, range = 0f..100f, step = 5f, hazeState = hazeState)
    }
}

@Preview(name = "PlaybackBar - paused", widthDp = 640, heightDp = 200)
@Composable
internal fun PlaybackBarPreview() {
    GlassPreview { hazeState ->
        PlaybackBar(hazeState = hazeState, onPrevious = {}, onPlayPause = {}, onNext = {})
    }
}

@Preview(name = "PlaybackBar - playing", widthDp = 640, heightDp = 200)
@Composable
internal fun PlaybackBarPlayingPreview() {
    GlassPreview { hazeState ->
        PlaybackBar(hazeState = hazeState, onPrevious = {}, onPlayPause = {}, onNext = {}, isPlaying = true)
    }
}

@Preview(name = "SidePanel - end", widthDp = 960, heightDp = 540)
@Composable
internal fun SidePanelPreview() {
    TvPreviewSurface {
        GeometricBackground(seed = PreviewSeed) { hazeState ->
            SidePanel(visible = true, side = PanelSide.End, hazeState = hazeState) {
                Text("Audio")
                Text("Subtitles")
                Text("Quality")
            }
        }
    }
}

@Preview(name = "StepDots", widthDp = 480, heightDp = 160)
@Composable
internal fun StepDotsPreview() {
    GlassPreview { _ ->
        Column(verticalArrangement = Arrangement.spacedBy(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            StepDots(count = 3, current = 0)
            StepDots(count = 3, current = 1)
            StepDots(count = 3, current = 2)
        }
    }
}

@Preview(name = "TabTray", widthDp = 960, heightDp = 200)
@Composable
internal fun TabTrayPreview() {
    GlassPreview { hazeState ->
        TabTray(tabs = previewToggles, onTabSelected = {}, hazeState = hazeState)
    }
}

@Preview(name = "ToggleGroup", widthDp = 960, heightDp = 200)
@Composable
internal fun ToggleGroupPreview() {
    GlassPreview { hazeState ->
        var toggles by remember { mutableStateOf(previewToggles) }
        ToggleGroup(
            toggles = toggles,
            hazeState = hazeState,
            onClick = { picked -> toggles = toggles.map { it.copy(selected = it.key == picked.key) } },
        )
    }
}

@Preview(name = "Glass icons", widthDp = 640, heightDp = 160)
@Composable
internal fun GlassIconsPreview() {
    GlassPreview { _ ->
        Row(horizontalArrangement = Arrangement.spacedBy(24.dp), verticalAlignment = Alignment.CenterVertically) {
            val icon = Modifier.size(32.dp)
            MenuIcon(icon)
            SearchIcon(icon)
            GearIcon(icon)
            MicIcon(icon)
            SkipIcon(forward = false, modifier = icon)
            PlayPauseIcon(morph = 0f, modifier = icon)
            PlayPauseIcon(morph = 1f, modifier = icon)
            SkipIcon(forward = true, modifier = icon)
        }
    }
}
