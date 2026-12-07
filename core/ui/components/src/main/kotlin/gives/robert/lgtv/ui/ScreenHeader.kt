package gives.robert.lgtv.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import gives.robert.lgtv.ui.glass.onBackgroundColor

/**
 * A screen title with an optional smaller [hint] under it, in the top-left TV-safe margin.
 * Place it inside the screen's Box: `ScreenHeader("Settings", modifier = Modifier.align(Alignment.TopStart))`.
 * [top]: the space above it (less for a screen that needs the height, with no top bar).
 */
@Composable
fun ScreenHeader(title: String, modifier: Modifier = Modifier, hint: String? = null, top: Dp = 72.dp) {
    // On the background itself, not on glass: black on a light picture, white on a dark one.
    val color = onBackgroundColor()
    Column(modifier.padding(start = 96.dp, top = top), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title, style = MaterialTheme.typography.headlineMedium, color = color)
        if (hint != null) {
            Text(hint, style = MaterialTheme.typography.bodyMedium, color = color.copy(alpha = 0.75f))
        }
    }
}
