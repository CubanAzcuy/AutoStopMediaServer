package gives.robert.lgtv.feature.gallery.impl

import androidx.compose.runtime.Composable
import androidx.compose.ui.tooling.preview.Preview
import gives.robert.lgtv.ui.TvPreviewSurface

@Preview(name = "ComponentGallery", widthDp = 960, heightDp = 540)
@Composable
internal fun ComponentGalleryPreview() {
    TvPreviewSurface { ComponentGalleryScreen(onOpen = {}) }
}

@Composable
internal fun ComponentDemoPreview(demo: Demo) {
    TvPreviewSurface { ComponentDemoScreen(demo) }
}

@Preview(name = "Demo: Buttons", widthDp = 960, heightDp = 540)
@Composable
internal fun ButtonsDemoPreview() = ComponentDemoPreview(Demo.Buttons)

@Preview(name = "Demo: Icons", widthDp = 960, heightDp = 540)
@Composable
internal fun IconsDemoPreview() = ComponentDemoPreview(Demo.Icons)
