package gives.robert.lgtv.feature.music.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.tooling.preview.Preview
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.ui.TvPreviewSurface

@Preview(name = "MusicPreview", widthDp = 960, heightDp = 540)
@Composable
internal fun MusicPreview() {
    TvPreviewSurface { MusicScreen(screen = Screen(MusicState()), hazeState = remember { HazeState() }) }
}
