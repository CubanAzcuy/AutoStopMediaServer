package gives.robert.lgtv.feature.serveradd.impl.panels

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.TvPreviewSurface
import gives.robert.lgtv.ui.board.BoardAccent
import gives.robert.lgtv.ui.glass.GeometricBackground
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.glass.palette

/*
 * Shared bits for the add-server panels. Each panel is a self-contained half-screen view:
 * it takes its own state, the screen's HazeState (for glass) and the event sink, and fills
 * whatever space its parent gives it.
 */

/** A line of plain text on glass. */
@Composable
internal fun PanelMessage(text: String, modifier: Modifier = Modifier, color: Color = LocalGlassColors.current.onGlass) {
    Text(text, modifier = modifier, style = MaterialTheme.typography.bodyLarge, color = color, textAlign = TextAlign.Center)
}

internal val PanelErrorColor = Color(0xFFFF6B6B)

internal fun ServerKind.label(): String = when (this) {
    ServerKind.JELLYFIN -> "Jellyfin"
    ServerKind.PLEX -> "Plex"
}

internal fun ServerKind.accent(): Color = when (this) {
    ServerKind.JELLYFIN -> BoardAccent.Jellyfin
    ServerKind.PLEX -> BoardAccent.Plex
}

/** Previews a panel at half a 1080p TV screen, on the server's background. */
@Composable
internal fun PanelPreview(kind: ServerKind = ServerKind.JELLYFIN, content: @Composable (HazeState) -> Unit) {
    TvPreviewSurface {
        GeometricBackground(palette = kind.palette()) { hazeState ->
            Box(Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) {
                content(hazeState)
            }
        }
    }
}
