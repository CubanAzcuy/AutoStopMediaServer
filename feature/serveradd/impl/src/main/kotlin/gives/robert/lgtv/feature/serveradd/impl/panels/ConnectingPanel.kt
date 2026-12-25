package gives.robert.lgtv.feature.serveradd.impl.panels

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.serveradd.impl.ServerAddPanel
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.glass.GlassCard
import gives.robert.lgtv.ui.glass.LocalGlassColors

/** Checking [ServerAddPanel.Connecting.address] and starting sign-in. BACK cancels (handled by the screen). */
@Composable
fun ConnectingPanel(panel: ServerAddPanel.Connecting, hazeState: HazeState, modifier: Modifier = Modifier) {
    GlassCard(hazeState, modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, spacing = 12.dp) {
        val ink = LocalGlassColors.current.onGlass
        Text("Connecting to", style = MaterialTheme.typography.titleLarge, color = ink)
        Text(panel.address, style = MaterialTheme.typography.bodySmall, color = ink, textAlign = TextAlign.Center)
    }
}

@Preview(name = "Panel: connecting", widthDp = 480, heightDp = 540)
@Composable
internal fun ConnectingPanelPreview() {
    PanelPreview { hazeState ->
        ConnectingPanel(ServerAddPanel.Connecting(ServerKind.JELLYFIN, "http://192.168.0.20:8096"), hazeState)
    }
}
