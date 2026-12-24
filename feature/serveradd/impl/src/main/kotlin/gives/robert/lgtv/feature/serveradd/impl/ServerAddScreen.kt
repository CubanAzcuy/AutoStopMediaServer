package gives.robert.lgtv.feature.serveradd.impl

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.serveradd.impl.panels.ChooseTypePanel
import gives.robert.lgtv.feature.serveradd.impl.panels.ConnectingPanel
import gives.robert.lgtv.feature.serveradd.impl.panels.EnterAddressPanel
import gives.robert.lgtv.feature.serveradd.impl.panels.SearchingPanel
import gives.robert.lgtv.feature.serveradd.impl.panels.ServersFoundPanel
import gives.robert.lgtv.feature.serveradd.impl.panels.SignInCodePanel
import gives.robert.lgtv.feature.serveradd.impl.panels.label
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.ui.R
import gives.robert.lgtv.ui.Scaffold
import gives.robert.lgtv.ui.SettingsAction
import gives.robert.lgtv.ui.TopAppBar
import gives.robert.lgtv.ui.glass.GeometricBackground
import gives.robert.lgtv.ui.glass.GeometricImages
import gives.robert.lgtv.ui.glass.GeometricPalette
import gives.robert.lgtv.ui.glass.LocalBackgroundSeed
import gives.robert.lgtv.ui.glass.StepDots
import gives.robert.lgtv.ui.glass.palette
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Choose type, find the server, sign in. */
private const val ServerAddSteps = 3

/**
 * Presentational only (a [Screen] in: its state to draw, its sink for events). The illustration half and the top bar stay put; the
 * other half shows the panel for [ServerAddState.panel] (each lives in `panels/`), cross-fading
 * as it changes, with [StepDots] under it.
 */
@Composable
fun ServerAddScreen(screen: Screen<ServerAddState, ServerAddEvent>) {
    val state = screen.state
    PrepareOtherPalette()
    BackHandler { screen.eventSink(ServerAddEvent.BackPressed) }
    // The background follows the state: the server type focused or picked.
    GeometricBackground(palette = state.background.palette()) { hazeState ->
        Scaffold(topBar = { TopAppBar(title = {}, actions = { SettingsAction(hazeState, onClick = { screen.eventSink(ServerAddEvent.SettingsClicked) }) }) }) { padding ->
            // Two halves side by side, filling the screen inside the TV-safe area, under the top bar.
            Row(
                modifier = Modifier.fillMaxSize().padding(padding),
                horizontalArrangement = Arrangement.spacedBy(48.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IllustrationHalf(state.panel.title(), Modifier.weight(1f))
                PanelHalf(state.panel, screen.eventSink, hazeState, Modifier.weight(1f).fillMaxHeight())
            }
        }
    }
}

/** Draws the Plex colours ahead of time, off the main thread, so the first swap is instant. */
@Composable
private fun PrepareOtherPalette() {
    val seed = LocalBackgroundSeed.current
    LaunchedEffect(seed) {
        withContext(Dispatchers.Default) { GeometricImages.get(seed, GeometricPalette.Plex) }
    }
}

/** The title over the illustration; only the title ever changes. */
@Composable
private fun IllustrationHalf(title: String, modifier: Modifier) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(title, modifier = Modifier.padding(bottom = 48.dp), style = MaterialTheme.typography.displaySmall)
        Image(
            painter = painterResource(id = R.drawable.man_on_sofa),
            contentDescription = null, // decoration: nothing for a screen reader to announce
            modifier = Modifier.fillMaxWidth(),
            contentScale = ContentScale.FillWidth,
        )
    }
}

/** One step at a time, cross-fading between steps, with the step dots under it. */
@Composable
private fun PanelHalf(panel: ServerAddPanel, eventSink: (ServerAddEvent) -> Unit, hazeState: HazeState, modifier: Modifier) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(24.dp)) {
        AnimatedContent(
            targetState = panel,
            // Typing or a new server found updates the panel in place; only a new step animates.
            contentKey = { it::class },
            transitionSpec = { fadeIn(tween(220)) togetherWith fadeOut(tween(120)) },
            modifier = Modifier.weight(1f).fillMaxWidth(),
            label = "ServerAddPanel",
        ) { shown ->
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { PanelFor(shown, eventSink, hazeState) }
        }
        StepDots(count = ServerAddSteps, current = panel.step())
    }
}

/** The panel for this step, given just the callbacks it uses. */
@Composable
private fun PanelFor(panel: ServerAddPanel, eventSink: (ServerAddEvent) -> Unit, hazeState: HazeState) {
    when (panel) {
        ServerAddPanel.ChooseType -> ChooseTypePanel(
            hazeState,
            onPicked = { kind -> eventSink(ServerAddEvent.TypePicked(kind)) },
            onHovered = { kind -> eventSink(ServerAddEvent.TypeHovered(kind)) },
        )
        is ServerAddPanel.Searching -> SearchingPanel(panel, hazeState)
        is ServerAddPanel.ServersFound -> ServersFoundPanel(
            panel,
            hazeState,
            onServerPicked = { server -> eventSink(ServerAddEvent.ServerPicked(server)) },
            onEnterAddress = { eventSink(ServerAddEvent.EnterAddressClicked) },
        )
        is ServerAddPanel.EnterAddress -> EnterAddressPanel(
            panel,
            hazeState,
            onAddressChanged = { address -> eventSink(ServerAddEvent.AddressChanged(address)) },
            onConnect = { eventSink(ServerAddEvent.ConnectClicked) },
        )
        is ServerAddPanel.Connecting -> ConnectingPanel(panel, hazeState)
        is ServerAddPanel.SignInCode -> SignInCodePanel(panel, hazeState)
    }
}

private fun ServerAddPanel.step(): Int = when (this) {
    ServerAddPanel.ChooseType -> 0
    is ServerAddPanel.Searching, is ServerAddPanel.ServersFound,
    is ServerAddPanel.EnterAddress, is ServerAddPanel.Connecting -> 1
    is ServerAddPanel.SignInCode -> 2
}

private fun ServerAddPanel.title(): String = when (this) {
    ServerAddPanel.ChooseType -> "Setup Server"
    is ServerAddPanel.Searching -> "Setup ${kind.label()} Server"
    is ServerAddPanel.ServersFound -> "Setup ${kind.label()} Server"
    is ServerAddPanel.EnterAddress -> "Setup ${kind.label()} Server"
    is ServerAddPanel.Connecting -> "Setup ${kind.label()} Server"
    is ServerAddPanel.SignInCode -> "Sign in to ${kind.label()}"
}
