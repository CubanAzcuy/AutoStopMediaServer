package gives.robert.lgtv.feature.serveradd.impl.panels

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.serveradd.impl.ServerAddPanel
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.QrCode
import gives.robert.lgtv.ui.glass.GlassCard
import gives.robert.lgtv.ui.glass.glassInset

/**
 * The code to approve ([ServerAddPanel.SignInCode.code]) on [ServerAddPanel.SignInCode.serverName]:
 * Quick Connect on Jellyfin, plex.tv/link for Plex. The presenter polls until it's approved;
 * [ServerAddPanel.SignInCode.error] is set if polling failed, and then the code is gone (it can't be
 * used any more). [ServerAddPanel.SignInCode.url], when set, is the page to enter the code on, shown
 * as a QR code. BACK is handled by the screen.
 */
@Composable
fun SignInCodePanel(
    panel: ServerAddPanel.SignInCode,
    hazeState: HazeState,
    modifier: Modifier = Modifier
) {
    GlassCard(hazeState, modifier) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {

            Text("Quick Pairing:", style = MaterialTheme.typography.titleLarge)
            Text(panel.serverName, style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center)

            val error = panel.error
            if (error != null) {
                PanelMessage(error, color = PanelErrorColor)
                PanelMessage("Press Back to try again.")
            } else {
                PanelMessage(panel.instruction())
                panel.url?.let { url ->
                    QrCode(
                        modifier = Modifier.padding(start = 24.dp, end = 24.dp),
                        data = url,
                        size = 160.dp,
                    )
                }
                CodeBoxes(panel.code)
            }
        }
    }
}

/** The code, one character per box. */
@Composable
private fun CodeBoxes(code: List<Char>) {
    Row {
        code.forEach { char ->
            Box(
                modifier = Modifier
                    .padding(4.dp)
                    .glassInset()
                    .padding(8.dp),         // put it before the padding
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = "$char",
                    style = MaterialTheme.typography.titleMedium.copy(fontFamily = FontFamily.SansSerif),
                )
            }
        }
    }
}

/** Where to enter the code. */
private fun ServerAddPanel.SignInCode.instruction(): String = when (kind) {
    ServerKind.JELLYFIN -> "Enter this code under Quick Connect in Jellyfin, on your phone or computer"
    ServerKind.PLEX -> "Enter this code at plex.tv/link, on your phone or computer"
}

@Preview(name = "Panel: sign-in code", widthDp = 480, heightDp = 540)
@Composable
internal fun SignInCodePanelPreview() {
    PanelPreview { hazeState ->
        SignInCodePanel(
            ServerAddPanel.SignInCode(
                ServerKind.JELLYFIN,
                "Den",
                "123456".toList(),
                url = "http://192.168.0.20:8096/web/#/quickconnect",
            ),
            hazeState,
        )
    }
}

@Preview(name = "Panel: Plex code", widthDp = 480, heightDp = 540)
@Composable
internal fun SignInCodePanelPlexPreview() {
    PanelPreview(ServerKind.PLEX) { hazeState ->
        SignInCodePanel(
            ServerAddPanel.SignInCode(ServerKind.PLEX, "Plex server", "WXYZ".toList()),
            hazeState,
        )
    }
}

@Preview(name = "Panel: sign-in code, expired", widthDp = 480, heightDp = 540)
@Composable
internal fun SignInCodePanelErrorPreview() {
    PanelPreview { hazeState ->
        SignInCodePanel(
            ServerAddPanel.SignInCode(ServerKind.JELLYFIN, "Den", "123456".toList(), error = "The code expired"),
            hazeState,
        )
    }
}
