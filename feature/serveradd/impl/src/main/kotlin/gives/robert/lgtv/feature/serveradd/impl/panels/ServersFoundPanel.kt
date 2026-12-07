package gives.robert.lgtv.feature.serveradd.impl.panels

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.serveradd.impl.ServerAddPanel
import gives.robert.lgtv.sdk.api.server.DiscoveredServer
import gives.robert.lgtv.sdk.api.server.ServerKind

/**
 * The servers that answered ([ServerAddPanel.ServersFound.servers]; more can arrive while it shows).
 * [onServerPicked] for a server, [onEnterAddress] to type one instead.
 */
@Composable
fun ServersFoundPanel(
    panel: ServerAddPanel.ServersFound,
    hazeState: HazeState,
    onServerPicked: (DiscoveredServer) -> Unit,
    onEnterAddress: () -> Unit,
    modifier: Modifier = Modifier,
) {
    // TODO: UI
}

@Preview(name = "Panel: servers found", widthDp = 480, heightDp = 540)
@Composable
internal fun ServersFoundPanelPreview() {
    PanelPreview { hazeState ->
        ServersFoundPanel(
            ServerAddPanel.ServersFound(
                ServerKind.JELLYFIN,
                listOf(
                    DiscoveredServer("1", "Den", "http://192.168.0.20:8096"),
                    DiscoveredServer("2", "Office", "http://192.168.0.31:8096"),
                ),
            ),
            hazeState,
            onServerPicked = {},
            onEnterAddress = {},
        )
    }
}
