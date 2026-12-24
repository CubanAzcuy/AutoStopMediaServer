package gives.robert.lgtv.ui

import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.board.BoardAccent
import gives.robert.lgtv.ui.board.BoardFrame
import gives.robert.lgtv.ui.board.BoardSize
import gives.robert.lgtv.ui.board.LoadingBoard
import gives.robert.lgtv.ui.glass.onBackgroundColor
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.Language
import gives.robert.lgtv.ui.loading.LoadingPhrases

// What a screen shows before its content: the loading board, or why it couldn't load. Every
// screen picks one of three the same way, from its state:
//
//     when {
//         content != null -> Content(content)
//         error != null -> ScreenError(error)
//         loading != null -> ScreenLoading(loading, hazeState)
//     }

/** How far the loading board sits in from the screen's bottom and end edges. */
private val LoadingInset = 12.dp

/**
 * What a loading board says while a screen loads, made by the presenter: where it's "heading"
 * ([destination]), the [phrases] it flips through, and its [accent] (the server's colour).
 */
data class LoadingMessage(val destination: String, val phrases: List<String>, val accent: Color)

/**
 * The loading board for a screen heading to [destination], in the shared loading words
 * ([LoadingPhrases]): the destination's name and every loading line, in [language].
 * Same input, same message, so states built from it still compare equal.
 */
fun LoadingPhrases.message(destination: Destination, accent: Color, language: Language = Language.Japanese) =
    LoadingMessage(destination(destination, language), phrases(language), accent)

/** [message], made once for the screen. Null once it isn't [loading]. */
@Composable
fun rememberLoadingMessage(phrases: LoadingPhrases, destination: Destination, accent: Color, loading: Boolean): LoadingMessage? {
    val message = remember(phrases, destination, accent) { phrases.message(destination, accent) }
    return message.takeIf { loading }
}

/** The server's colour, for a loading board's accent. */
fun ServerKind.boardAccent(): Color = when (this) {
    ServerKind.JELLYFIN -> BoardAccent.Jellyfin
    ServerKind.PLEX -> BoardAccent.Plex
}

/** A screen loading: the departure board, glass, [LoadingInset] in from the bottom-right corner. */
@Composable
fun BoxScope.ScreenLoading(message: LoadingMessage, hazeState: HazeState) {
    LoadingBoard(
        destination = message.destination,
        phrases = message.phrases,
        accent = message.accent,
        modifier = Modifier.align(Alignment.BottomEnd).padding(end = LoadingInset, bottom = LoadingInset),
        size = BoardSize.Medium,
        frame = BoardFrame.Glass,
        hazeState = hazeState,
    )
}

/** A screen that couldn't load: [message] in the middle, instead of loading forever. */
@Composable
fun BoxScope.ScreenError(message: String) {
    Text(
        message,
        style = MaterialTheme.typography.headlineSmall,
        color = onBackgroundColor(),
        modifier = Modifier.align(Alignment.Center).padding(48.dp),
    )
}
