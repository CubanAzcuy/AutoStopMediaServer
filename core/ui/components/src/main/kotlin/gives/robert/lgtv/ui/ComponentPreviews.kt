package gives.robert.lgtv.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Text
import gives.robert.lgtv.ui.glass.GeometricBackground

// Previews for the layout pieces in core/ui/components (scaffold, top bars, header, text field, QR code).

@Preview(name = "Scaffold - TopAppBar", widthDp = 960, heightDp = 540)
@Composable
internal fun ScaffoldTopAppBarPreview() {
    TvPreviewSurface {
        GeometricBackground(seed = 7) { hazeState ->
            Scaffold(
                topBar = {
                    TopAppBar(
                        title = { Text("Add a server") },
                        actions = { SettingsAction(hazeState, onClick = {}) },
                    )
                },
            ) { padding ->
                Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) { Text("Content") }
            }
        }
    }
}

@Preview(name = "Scaffold - CenterAlignedTopAppBar", widthDp = 960, heightDp = 540)
@Composable
internal fun ScaffoldCenterAlignedPreview() {
    TvPreviewSurface {
        GeometricBackground(seed = 7) { hazeState ->
            Scaffold(
                topBar = {
                    CenterAlignedTopAppBar(
                        center = { TabBar(tabs = listOf("Home" to "Home", "Movies" to "Movies"), selected = "Home", onSelect = {}) },
                        actions = { SettingsAction(hazeState, onClick = {}) },
                    )
                },
            ) { padding ->
                Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) { Text("Content") }
            }
        }
    }
}

@Preview(name = "SectionScaffold", widthDp = 960, heightDp = 540)
@Composable
internal fun SectionScaffoldPreview() {
    TvPreviewSurface {
        SectionScaffold(title = "Movies", tabBar = { Text("Tabs") }, onSettings = {})
    }
}

@Preview(name = "ScreenHeader", widthDp = 960, heightDp = 200)
@Composable
internal fun ScreenHeaderPreview() {
    TvPreviewSurface {
        Column(Modifier.padding(32.dp), verticalArrangement = Arrangement.spacedBy(24.dp)) {
            ScreenHeader(title = "Choose a server")
            ScreenHeader(title = "Choose a server", hint = "Press OK to connect")
        }
    }
}

@Preview(name = "TvTextField", widthDp = 640, heightDp = 160)
@Composable
internal fun TvTextFieldPreview() {
    TvPreviewSurface {
        Box(Modifier.padding(32.dp)) { TvTextField(value = "192.168.0.99:8096", onValueChange = {}) }
    }
}

@Preview(name = "QrCode", widthDp = 320, heightDp = 320)
@Composable
internal fun QrCodePreview() {
    TvPreviewSurface {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            QrCode(data = "http://192.168.0.99:8096/web/#/quickconnect")
        }
    }
}
