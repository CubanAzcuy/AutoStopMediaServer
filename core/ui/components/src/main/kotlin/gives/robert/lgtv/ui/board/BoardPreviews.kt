package gives.robert.lgtv.ui.board

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import gives.robert.lgtv.ui.TvPreviewSurface

// Previews for the departure board. The flaps animate in to their text, so a static preview
// shows the settled board; use interactive mode to watch them flip.

@Composable
private fun BoardPreview(content: @Composable () -> Unit) {
    TvPreviewSurface {
        Box(Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) { content() }
    }
}

@Preview(name = "DepartureBoard - flap, Japanese", widthDp = 800, heightDp = 300)
@Composable
internal fun DepartureBoardFlapPreview() {
    BoardPreview {
        DepartureBoard(destination = "サーバー追加", message = "サーバーを探しています", accent = BoardAccent.Jellyfin)
    }
}

@Preview(name = "DepartureBoard - LED, English", widthDp = 800, heightDp = 300)
@Composable
internal fun DepartureBoardLedPreview() {
    BoardPreview {
        DepartureBoard(
            destination = "Add server",
            message = "Looking for servers",
            accent = BoardAccent.Plex,
            style = BoardStyle.Led,
            text = BoardText.English,
        )
    }
}

@Preview(name = "LoadingBoard", widthDp = 800, heightDp = 300)
@Composable
internal fun LoadingBoardPreview() {
    BoardPreview {
        LoadingBoard(
            destination = "サーバー追加",
            phrases = listOf("サーバーを探しています", "まもなく発車します"),
            accent = BoardAccent.Jellyfin,
        )
    }
}

@Preview(name = "FlapText", widthDp = 640, heightDp = 160)
@Composable
internal fun FlapTextPreview() {
    BoardPreview { FlapText(text = "LOOKING GLASS", fontSize = 32.sp, wide = false) }
}
