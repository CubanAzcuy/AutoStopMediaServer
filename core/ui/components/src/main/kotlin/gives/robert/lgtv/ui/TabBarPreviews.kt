package gives.robert.lgtv.ui

import androidx.compose.runtime.Composable
import androidx.compose.ui.tooling.preview.Preview

@Preview(name = "TabBar - Home selected", widthDp = 960, heightDp = 120)
@Composable
internal fun TabBarHomePreview() {
    TvPreviewSurface {
        TabBar(tabs = previewTabs, selected = "Home", onSelect = {})
    }
}

@Preview(name = "TabBar - Movies selected", widthDp = 960, heightDp = 120)
@Composable
internal fun TabBarMoviesPreview() {
    TvPreviewSurface {
        TabBar(tabs = previewTabs, selected = "Movies", onSelect = {})
    }
}

private val previewTabs: List<Pair<String, String>> = listOf(
    "Home" to "Home",
    "Search" to "Search",
    "Movies" to "Movies",
    "Music" to "Music",
    "Shows" to "Shows",
)
