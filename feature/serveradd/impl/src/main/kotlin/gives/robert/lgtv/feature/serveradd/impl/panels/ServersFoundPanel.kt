package gives.robert.lgtv.feature.serveradd.impl.panels

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Button
import androidx.tv.material3.ClickableSurfaceDefaults
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Surface
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.serveradd.impl.ServerAddPanel
import gives.robert.lgtv.sdk.api.server.DiscoveredServer
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.glass.GlassCard
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.requestWhenReady

private val ServerRowShape = RoundedCornerShape(16.dp)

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
    val first = remember { FocusRequester() }
    // A lazy list crashes on a repeated key.
    val servers = remember(panel.servers) { panel.servers.distinctBy { server -> server.id } }
    // Once, as the panel appears: servers arriving later must not take focus back.
    LaunchedEffect(Unit) { first.requestWhenReady() }

    GlassCard(hazeState, modifier.fillMaxWidth(), spacing = 16.dp) {
        Text(
            "${panel.kind.label()} servers found",
            style = MaterialTheme.typography.titleLarge,
            color = LocalGlassColors.current.onGlass,
        )
        LazyColumn(
            // Takes what the button leaves.
            modifier = Modifier.weight(1f, fill = false),
            // Room for the focused row's growth.
            contentPadding = PaddingValues(horizontal = 8.dp, vertical = 4.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            itemsIndexed(servers, key = { _, server -> server.id }, contentType = { _, _ -> "server" }) { index, server ->
                ServerRow(
                    server,
                    onClick = { onServerPicked(server) },
                    modifier = if (index == 0) Modifier.focusRequester(first) else Modifier,
                )
            }
        }
        Button(onClick = onEnterAddress, modifier = Modifier.align(Alignment.CenterHorizontally)) {
            Text("Enter an address")
        }
    }
}

/** A found server: its name, and its address under it. White with black text when focused. */
@Composable
private fun ServerRow(server: DiscoveredServer, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Surface(
        onClick = onClick,
        modifier = modifier.fillMaxWidth(),
        shape = ClickableSurfaceDefaults.shape(ServerRowShape),
        scale = ClickableSurfaceDefaults.scale(focusedScale = 1.03f),
        colors = ClickableSurfaceDefaults.colors(
            containerColor = Color.White.copy(alpha = 0.08f),
            contentColor = Color.White,
            focusedContainerColor = Color.White,
            focusedContentColor = Color.Black,
        ),
    ) {
        Column(Modifier.padding(horizontal = 18.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(server.name, style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (server.address.isNotEmpty()) {
                Text(server.address, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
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
