package gives.robert.lgtv.feature.music.impl

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.presenter.Screen

/**
 * Presentational only (a [Screen] in: its state to draw, its sink for events): the Music tab's content, under Main's bar. Main draws the background, the
 * tab bar and Settings, so this is just what goes below them. Empty for now.
 */
@Composable
fun MusicScreen(screen: Screen<MusicState, MusicEvent>, hazeState: HazeState, modifier: Modifier = Modifier) {
    val state = screen.state
    Box(modifier.fillMaxSize())
}
