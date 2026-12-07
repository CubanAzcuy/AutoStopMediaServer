package gives.robert.lgtv.feature.music.impl

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import dev.chrisbanes.haze.HazeState

/**
 * Presentational only (state in, no event sink: any action is a callback the presenter puts in
 * the state): the Music tab's content, under Main's bar. Main draws the background, the
 * tab bar and Settings, so this is just what goes below them. Empty for now.
 */
@Composable
fun MusicScreen(state: MusicState, hazeState: HazeState, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxSize())
}
