package gives.robert.lgtv.feature.movies.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.tooling.preview.Preview
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.ui.TvPreviewSurface

@Preview(name = "MoviesPreview", widthDp = 960, heightDp = 540)
@Composable
internal fun MoviesPreview() {
    TvPreviewSurface { MoviesScreen(screen = Screen(MoviesState()), hazeState = remember { HazeState() }) }
}
