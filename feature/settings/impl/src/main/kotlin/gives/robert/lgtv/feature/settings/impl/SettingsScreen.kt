package gives.robert.lgtv.feature.settings.impl

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Text
import gives.robert.lgtv.feature.gallery.api.ComponentGallery
import gives.robert.lgtv.feature.settings.api.Attributions
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.ui.Scaffold
import gives.robert.lgtv.ui.TopAppBar
import gives.robert.lgtv.ui.glass.GeometricBackground
import gives.robert.lgtv.ui.glass.GlassButton

/** Settings has no presenter yet: its buttons only navigate, so the route wires them to [navigator]. */
@Composable
fun SettingsRoute(navigator: Navigator) {
    SettingsScreen(
        onComponents = { navigator.push(ComponentGallery) },
        onAttributions = { navigator.push(Attributions) },
    )
}

/** The settings menu. For now it holds the component test screens and the attributions. */
@Composable
fun SettingsScreen(onComponents: () -> Unit, onAttributions: () -> Unit) {
    val first = remember { FocusRequester() }
    GeometricBackground { hazeState ->
        Scaffold(topBar = { TopAppBar(title = { Text("Settings") }) }) { padding ->
            Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) {
                    GlassButton(
                        label = "Component tests",
                        hazeState = hazeState,
                        onClick = onComponents,
                        modifier = Modifier.focusRequester(first),
                    )
                    GlassButton(label = "Attributions", hazeState = hazeState, onClick = onAttributions)
                }
            }
        }
    }
    SideEffect(Unit) { runCatching { first.requestFocus() } }
}
