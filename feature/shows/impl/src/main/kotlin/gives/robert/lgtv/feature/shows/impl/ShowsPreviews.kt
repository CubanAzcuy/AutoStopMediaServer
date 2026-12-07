package gives.robert.lgtv.feature.shows.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.tooling.preview.Preview
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.ui.TvPreviewSurface

@Preview(name = "ShowsPreview", widthDp = 960, heightDp = 540)
@Composable
internal fun ShowsPreview() {
    TvPreviewSurface { ShowsScreen(state = ShowsState(), hazeState = remember { HazeState() }) }
}
