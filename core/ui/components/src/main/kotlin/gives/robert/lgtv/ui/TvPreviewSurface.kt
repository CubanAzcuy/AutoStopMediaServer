package gives.robert.lgtv.ui

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Surface
import androidx.tv.material3.SurfaceDefaults

/** Same dark background and text colours the app uses; wrap previews and UI tests in it. */
@Composable
fun TvPreviewSurface(content: @Composable () -> Unit) {
    MaterialTheme(typography = appTypography()) {
        Surface(
            modifier = Modifier.fillMaxSize(),
            colors = SurfaceDefaults.colors(containerColor = Color(0xFF1E1F23), contentColor = Color.White),
        ) {
            content()
        }
    }
}
