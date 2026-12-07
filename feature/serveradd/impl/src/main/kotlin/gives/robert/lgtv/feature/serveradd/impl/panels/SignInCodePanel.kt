package gives.robert.lgtv.feature.serveradd.impl.panels

import android.widget.Space
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Button
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.serveradd.impl.ServerAddPanel
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.QrCode
import gives.robert.lgtv.ui.glass.GlassCard
import gives.robert.lgtv.ui.glass.GlassTextField
import gives.robert.lgtv.ui.glass.glassInset

/**
 * The code to approve ([ServerAddPanel.SignInCode.code]) on [ServerAddPanel.SignInCode.serverName]:
 * Quick Connect on Jellyfin, plex.tv/link for Plex. The presenter polls until it's approved;
 * [ServerAddPanel.SignInCode.error] is set if polling failed. [ServerAddPanel.SignInCode.url], when set,
 * is the page to enter the code on; show it with `QrCode(url)` / `qrCodeImage(url, w, h)`.
 */
@Composable
fun SignInCodePanel(
    panel: ServerAddPanel.SignInCode,
    hazeState: HazeState,
    modifier: Modifier = Modifier
) {
    val field = remember { FocusRequester() }
    SideEffect(Unit) { runCatching { field.requestFocus() } }   // start focused on the field

    GlassCard(hazeState) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {

            Text("Quick Pairing:", style = MaterialTheme.typography.titleLarge)

            if (panel.url != null) {
                QrCode(
                    modifier = Modifier.padding(start = 24.dp, end = 24.dp),
                    data = panel.url
                )
            }

            Row {
                panel.code.forEachIndexed { index, char ->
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
    }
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
