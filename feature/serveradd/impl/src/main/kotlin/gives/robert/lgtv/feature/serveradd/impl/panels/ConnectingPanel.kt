package gives.robert.lgtv.feature.serveradd.impl.panels

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.serveradd.impl.ServerAddPanel
import gives.robert.lgtv.sdk.api.server.ServerKind

/** Checking [ServerAddPanel.Connecting.address] and starting sign-in. BACK cancels (handled by the screen). */
@Composable
fun ConnectingPanel(panel: ServerAddPanel.Connecting, hazeState: HazeState, modifier: Modifier = Modifier) {
    // TODO: UI
}

@Preview(name = "Panel: connecting", widthDp = 480, heightDp = 540)
@Composable
internal fun ConnectingPanelPreview() {
    PanelPreview { hazeState ->
        ConnectingPanel(ServerAddPanel.Connecting(ServerKind.JELLYFIN, "http://192.168.0.20:8096"), hazeState)
    }
}
