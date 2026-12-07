package gives.robert.lgtv.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Button
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import gives.robert.lgtv.ui.glass.GeometricBackground

/** Horizontal tab bar. The selected tab is marked with a bullet. */
@Composable
fun <T> TabBar(tabs: List<Pair<T, String>>, selected: T, onSelect: (T) -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
        tabs.forEach { (key, label) ->
            Button(onClick = { onSelect(key) }) {
                Text(text = if (key == selected) "• $label" else label)
            }
        }
    }
}

/**
 * Common layout for a top-level section: the [tabBar] centred in the top bar with the settings
 * gear at the end ([onSettings]), and the [title] in the middle of the page, over the default background.
 */
@Composable
fun SectionScaffold(title: String, tabBar: @Composable () -> Unit, onSettings: () -> Unit) {
    GeometricBackground { hazeState ->
        Scaffold(
            topBar = {
                CenterAlignedTopAppBar(
                    center = tabBar,
                    actions = { SettingsAction(hazeState, onClick = onSettings) },
                )
            },
        ) { padding ->
            Box(
                modifier = Modifier.fillMaxSize().padding(padding),
                contentAlignment = Alignment.Center,
            ) {
                Text(text = title, style = MaterialTheme.typography.displayMedium)
            }
        }
    }
}
