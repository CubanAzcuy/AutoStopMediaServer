import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

let galleryIntro = "Test screens for each UI component."

/// Lists the component test screens. `onOpen` opens one. In the TV style rows of buttons, in the
/// phone style a list under a bar with Back: `GalleryList` is the one for the form now (the general
/// one here, the phone's in the folder `phone`; the build writes the chooser).
@Composable
public func ComponentGalleryScreen(
    onOpen: @escaping (Demo) -> Void,
    onBack: @escaping () -> Void,
    modifier: Modifier = .empty,
) {
    // The demo opened last, so Back lands on it instead of the first button.
    let lastOpened = rememberSaveable { mutableStateOf(0) }
    GeometricBackground(modifier: modifier.then(underPlatformTopBar())) { hazeState in
        GalleryList(
            hazeState: hazeState,
            lastOpened: lastOpened.value,
            onOpen: { demo in
                lastOpened.value = Demo.allCases.firstIndex(of: demo) ?? 0
                onOpen(demo)
            },
            onBack: onBack,
        )
    }
}
