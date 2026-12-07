package gives.robert.lgtv.feature.settings.impl

import androidx.compose.runtime.Composable
import androidx.compose.ui.tooling.preview.Preview
import gives.robert.lgtv.ui.TvPreviewSurface

private val sampleOpenSource = listOf(
    Credit("Haze", "2.1.0 · Apache-2.0", "https://github.com/chrisbanes/haze", "Apache License\nVersion 2.0, January 2004\n…"),
    Credit("Jellyfin SDK", "1.9.4 · LGPL-3.0-only", "https://github.com/jellyfin/jellyfin-sdk-kotlin", "GNU LESSER GENERAL PUBLIC LICENSE\nVersion 3, 29 June 2007\n…"),
    Credit("SLF4J API", "2.0.17 · MIT", "https://www.slf4j.org", "MIT License\n…"),
)

@Preview(name = "Settings", widthDp = 960, heightDp = 540)
@Composable
internal fun SettingsPreview() {
    TvPreviewSurface { SettingsScreen(onComponents = {}, onAttributions = {}) }
}

@Preview(name = "Attributions", widthDp = 960, heightDp = 540)
@Composable
internal fun AttributionsPreview() {
    TvPreviewSurface { AttributionsScreen(art = ArtCredits, openSource = sampleOpenSource) }
}
