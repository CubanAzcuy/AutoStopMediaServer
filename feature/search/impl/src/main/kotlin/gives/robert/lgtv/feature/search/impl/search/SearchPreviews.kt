package gives.robert.lgtv.feature.search.impl.search

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.tooling.preview.Preview
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.ui.TvPreviewSurface

@Preview(name = "SearchPreview", widthDp = 960, heightDp = 540)
@Composable
internal fun SearchPreview() {
    TvPreviewSurface { SearchScreen(state = SearchState(), hazeState = remember { HazeState() }) }
}
