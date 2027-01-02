import FeatureGalleryApi
import FeatureGalleryImpl
import FeatureServerAddApi
import SwiftMultiplatform
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime

/// What the tools draw into pictures, and the first is what the window opens on. A picture is taken
/// a second after its screen starts, before the boot log is done, so the screen after it has a
/// picture of its own.
public func linuxScreens(_ component: AppComponent) -> [(name: String, content: () -> Void)] {
    [
        ("app", { App(component) }),
        ("setup", { App(component, startingAt: AnyNavKey(ServerAdd())) }),
        ("gallery", { App(component, startingAt: AnyNavKey(ComponentGallery())) }),
    ]
        + Demo.allCases.map { demo in
            ("gallery-\(demo.rawValue)", { App(component, startingAt: AnyNavKey(demo.key)) })
        }
}
