package gives.robert.lgtv.feature.serveradd.impl.panels

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.R
import gives.robert.lgtv.ui.glass.GlassButton

/** Jellyfin or Plex. Focus calls [onHovered] (for the background), OK [onPicked]. Jellyfin starts focused. */
@Composable
fun ChooseTypePanel(
    hazeState: HazeState,
    onPicked: (ServerKind) -> Unit,
    onHovered: (ServerKind) -> Unit,
    modifier: Modifier = Modifier,
) {
    val jellyfinFocus = remember { FocusRequester() }
    SideEffect(Unit) { runCatching { jellyfinFocus.requestFocus() } }
    Column(
        modifier = modifier,
        verticalArrangement = Arrangement.spacedBy(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text("Select Server Type:", style = MaterialTheme.typography.titleMedium)
        ServerTypeButton(
            ServerKind.JELLYFIN,
            R.drawable.ic_jellyfin,
            hazeState,
            onPicked,
            onHovered,
            Modifier.focusRequester(jellyfinFocus),
        )
        ServerTypeButton(ServerKind.PLEX, R.drawable.ic_plex, hazeState, onPicked, onHovered)
    }
}

/** One server type: icon on the left, label after it. */
@Composable
private fun ServerTypeButton(
    kind: ServerKind,
    @DrawableRes icon: Int,
    hazeState: HazeState,
    onPicked: (ServerKind) -> Unit,
    onHovered: (ServerKind) -> Unit,
    modifier: Modifier = Modifier,
) {
    GlassButton(
        label = kind.label(),
        hazeState = hazeState,
        onClick = { onPicked(kind) },
        modifier = modifier
            .width(200.dp)
            .onFocusChanged { if (it.isFocused) onHovered(kind) },
        contentAlignment = Alignment.CenterStart,
        iconSpacing = 16.dp,
    ) {
        // Image, not Icon: Icon tints the drawable one colour, losing the logo's gradient.
        Image(painterResource(icon), contentDescription = null, modifier = Modifier.size(28.dp))
    }
}

@Preview(name = "Panel: choose type", widthDp = 480, heightDp = 540)
@Composable
internal fun ChooseTypePanelPreview() {
    PanelPreview { hazeState -> ChooseTypePanel(hazeState, onPicked = {}, onHovered = {}) }
}
