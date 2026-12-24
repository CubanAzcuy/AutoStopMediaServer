package gives.robert.lgtv.feature.main.impl.main

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview
import androidx.tv.material3.Text
import gives.robert.lgtv.feature.main.api.MainTab
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.ui.TvPreviewSurface

@Preview(name = "Main - Home tab", widthDp = 960, heightDp = 540)
@Composable
internal fun MainHomePreview() {
    MainPreview(MainTab.Home)
}

@Preview(name = "Main - Movies tab", widthDp = 960, heightDp = 540)
@Composable
internal fun MainMoviesPreview() {
    MainPreview(MainTab.Movies)
}

/** The shell with a stand-in for the screen under the bar (the real one comes from the shell's stack). */
@Composable
private fun MainPreview(tab: MainTab) {
    TvPreviewSurface {
        MainScreen(screen = Screen(MainState(selected = tab.key()))) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { Text("${tab.name} screen") }
        }
    }
}
