package gives.robert.lgtv.feature.serveradd.impl.panels

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.serveradd.impl.ServerAddPanel
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.board.BoardFrame
import gives.robert.lgtv.ui.board.LoadingBoard

/** Looking for servers: the departure board, in the bottom corner of the half, in the server's colour. */
@Composable
fun SearchingPanel(panel: ServerAddPanel.Searching, hazeState: HazeState, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxSize()) {
        LoadingBoard(
            destination = panel.destinationName,
            phrases = panel.loadingLines,
            accent = panel.kind.accent(),
            frame = BoardFrame.Glass,
            hazeState = hazeState,
            modifier = Modifier.align(Alignment.BottomEnd),
        )
    }
}

@Preview(name = "Panel: searching", widthDp = 480, heightDp = 540)
@Composable
internal fun SearchingPanelPreview() {
    PanelPreview { hazeState ->
        SearchingPanel(
            ServerAddPanel.Searching(ServerKind.JELLYFIN, listOf("ポップコーンの受け取りを改善する"), "サーバーを追加する"),
            hazeState,
        )
    }
}
