package gives.robert.lgtv.feature.serveradd.impl.panels

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Button
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.serveradd.impl.ServerAddPanel
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.glass.GlassCard
import gives.robert.lgtv.ui.glass.GlassCardShape
import gives.robert.lgtv.ui.glass.GlassTextField
import gives.robert.lgtv.ui.glass.LocalGlassColors

/**
 * Typing the server's address ([ServerAddPanel.EnterAddress.address]); [ServerAddPanel.EnterAddress.error]
 * is why the last try failed, if it did.
 * [onAddressChanged] as it's typed, [onConnect] to try it.
 */
@Composable
fun EnterAddressPanel(
    panel: ServerAddPanel.EnterAddress,
    hazeState: HazeState,
    onAddressChanged: (String) -> Unit,
    onConnect: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val field = remember { FocusRequester() }
    SideEffect(Unit) { runCatching { field.requestFocus() } }   // start focused on the field

    GlassCard(hazeState, modifier.fillMaxWidth()) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            GlassTextField(
                value = panel.address,
                onValueChange = onAddressChanged,
                label = "Server address",
                placeholder = "http://192.168.1.20:8096",
                supportingText = "Include the port",
                errorText = panel.error,                 // non-null turns it red and shows the message
                keyboardOptions = KeyboardOptions(
                    keyboardType = KeyboardType.Uri,
                    imeAction = ImeAction.Go
                ),
                onImeAction = onConnect,   // the keyboard's Go key
                modifier = Modifier
                    .fillMaxWidth()
                    .focusRequester(field),
            )

            Button(onClick = onConnect) {
                Text("Confirm")
            }
        }
    }
}

@Preview(name = "Panel: enter address", widthDp = 480, heightDp = 540)
@Composable
internal fun EnterAddressPanelPreview() {
    PanelPreview { hazeState ->
        EnterAddressPanel(
            ServerAddPanel.EnterAddress(ServerKind.JELLYFIN, ""),
            hazeState,
            onAddressChanged = {},
            onConnect = {},
        )
    }
}

@Preview(name = "Panel: enter address, error", widthDp = 480, heightDp = 540)
@Composable
internal fun EnterAddressPanelErrorPreview() {
    PanelPreview(ServerKind.PLEX) { hazeState ->
        EnterAddressPanel(
            ServerAddPanel.EnterAddress(
                ServerKind.PLEX,
                "http://192.168.0.5",
                "Couldn't reach http://192.168.0.5"
            ),
            hazeState,
            onAddressChanged = {},
            onConnect = {},
        )
    }
}
