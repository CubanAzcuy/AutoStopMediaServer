// The component gallery (`feature/gallery`) as a web page: the list of demos, and the one that is
// open.
import CoreNavigation
import CoreUI
import FeatureGalleryApi
import FeatureGalleryImpl
import SwiftMultiplatform
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime
import SwiftMultiplatformWebBrowser

/// The gallery and at most one demo over it.
final class GalleryStack: Navigator {
    let demo = mutableStateOf(nil as ComponentDemo?)

    func push(_ destination: any NavKey) { demo.value = destination as? ComponentDemo }
    func showBeside(_ destination: any NavKey) {}
    func goTo(_ root: any NavKey, above: [any NavKey]) { demo.value = above.last as? ComponentDemo }
    func back() { demo.value = nil }
}

@Composable
func GalleryApp(_ stack: GalleryStack) {
    HourGlassTheme {
        BackHandler(enabled: stack.demo.value != nil) { stack.back() }
        if let demo = stack.demo.value {
            key(demo.id) { ComponentDemoRoute(key: demo, navigator: stack) }
        } else {
            ComponentGalleryRoute(navigator: stack)
        }
    }
}

let stack = GalleryStack()
runWebApp { GalleryApp(stack) }
