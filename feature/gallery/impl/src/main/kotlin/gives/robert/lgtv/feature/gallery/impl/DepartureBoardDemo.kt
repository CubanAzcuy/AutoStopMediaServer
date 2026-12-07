package gives.robert.lgtv.feature.gallery.impl

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.board.BadgeStyle
import gives.robert.lgtv.ui.board.BoardAccent
import gives.robert.lgtv.ui.board.BoardFrame
import gives.robert.lgtv.ui.board.BoardStyle
import gives.robert.lgtv.ui.board.BoardText
import gives.robert.lgtv.ui.board.LoadingBoard
import gives.robert.lgtv.ui.glass.GeometricBackground
import gives.robert.lgtv.ui.glass.Toggle
import gives.robert.lgtv.ui.glass.ToggleGroup
import gives.robert.lgtv.ui.glass.palette
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.Language

/**
 * The loading departure board as it will sit in the app: in the bottom-right corner, 32dp from
 * the edges, half the screen wide by default (the size row tries 40%, 45%, 50% and 55%). The rows in the middle switch its look, frame,
 * platform badge, server colour and destination; the message line loops on its own.
 */
@Composable
internal fun DepartureBoardDemo() {
    val phrases = remember { DefaultLoadingPhrases() }
    var style by remember { mutableStateOf(BoardStyle.Flap) }
    var frame by remember { mutableStateOf(BoardFrame.Glass) }
    var badge by remember { mutableStateOf(BadgeStyle.Filled) }
    var server by remember { mutableStateOf(ServerKind.JELLYFIN) }
    var destination by remember { mutableStateOf(Destination.Loading) }
    // Board width as a fraction of the screen: 2x to 2.75x the original fifth.
    val sizes = listOf(0.4f, 0.45f, 0.5f, 0.55f)
    var size by remember { mutableStateOf(2) }
    val destinations = listOf(Destination.Loading, Destination.AddServer, Destination.SelectUser, Destination.Home, Destination.Settings)
    var language by remember { mutableStateOf(Language.Japanese) }
    val lines = remember(language) { phrases.phrases(language).shuffled() }

    GeometricBackground(palette = server.palette()) { hazeState ->
        Column(
            modifier = Modifier.align(Alignment.Center),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Options(hazeState, listOf("Size 2×", "Size 2.25×", "Size 2.5×", "Size 2.75×"), size) { size = it }
            // Listed by label, not enum order (BoardStyle declares Led first).
            val looks = listOf("Flip" to BoardStyle.Flap, "LED" to BoardStyle.Led)
            Options(hazeState, looks.map { it.first }, looks.indexOfFirst { it.second == style }) { style = looks[it].second }
            Options(hazeState, listOf("Solid frame", "Glass frame"), BoardFrame.entries.indexOf(frame)) { frame = BoardFrame.entries[it] }
            Options(hazeState, listOf("Filled 1", "Outline 1", "Plain 1"), BadgeStyle.entries.indexOf(badge)) { badge = BadgeStyle.entries[it] }
            Options(hazeState, listOf("Jellyfin", "Plex"), if (server == ServerKind.PLEX) 1 else 0) {
                server = if (it == 1) ServerKind.PLEX else ServerKind.JELLYFIN
            }
            Options(hazeState, listOf("日本語", "English"), if (language == Language.English) 1 else 0) {
                language = if (it == 1) Language.English else Language.Japanese
            }
            Options(hazeState, destinations.map { phrases.destination(it, language) }, destinations.indexOf(destination)) {
                destination = destinations[it]
            }
        }
        // The loading board: bottom right, 32dp in, at the picked width (half the screen by default).
        LoadingBoard(
            destination = phrases.destination(destination, language),
            phrases = lines,
            accent = if (server == ServerKind.PLEX) BoardAccent.Plex else BoardAccent.Jellyfin,
            style = style,
            frame = frame,
            badge = badge,
            text = if (language == Language.English) BoardText.English else BoardText.Japanese,
            hazeState = hazeState,
            modifier = Modifier.align(Alignment.BottomEnd).padding(32.dp).fillMaxWidth(sizes[size]),
        )
    }
}

/** A row of choices; [selected] is the index of the current one. */
@Composable
private fun Options(hazeState: HazeState, labels: List<String>, selected: Int, onSelect: (Int) -> Unit) {
    ToggleGroup(
        toggles = labels.mapIndexed { i, label -> Toggle(label, key = i, selected = i == selected) },
        hazeState = hazeState,
        onClick = { onSelect(it.key) },
    )
}
