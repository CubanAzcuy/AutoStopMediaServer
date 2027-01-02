import CoreNavigation
import FeatureGalleryApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The gallery (`ComponentGallery`), opening each demo through `navigator`. No presenter: it shows
/// no data.
@Composable
public func ComponentGalleryRoute(
    navigator: any Navigator,
    modifier: Modifier = .empty,
) {
    ComponentGalleryScreen(
        onOpen: { demo in navigator.push(demo.key) },
        onBack: { navigator.back() },
        modifier: modifier,
    )
}

/// One demo (`ComponentDemo`). A name that isn't in the list shows nothing.
@Composable
public func ComponentDemoRoute(key: ComponentDemo, navigator: any Navigator) {
    if let demo = Demo(key: key) {
        ComponentDemoScreen(demo, onBack: { navigator.back() })
    }
}
