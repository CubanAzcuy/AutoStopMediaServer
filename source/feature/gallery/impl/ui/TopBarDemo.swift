import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// What the top bar demo has been set to.
struct TopBarDemoState: DemoState {
    var centered = true
    var showSettings = true
    var tab = 0
    var settingsClicks = 0
    var titleOnScroll = false
}

/// The real Scaffold and top bars, full screen, so their spacing can be checked on the TV. In the
/// phone style, the phone's own bar: `TopBarDemoBody` is the one for the form now (the general one
/// beside this file, the phone's in the folder `phone`; the build writes the chooser).
@Composable
func TopBarDemo(onBack: @escaping () -> Void) {
    let state = remember { mutableStateOf(TopBarDemoState()) }
    GeometricBackground(modifier: underPlatformTopBar()) { hazeState in
        TopBarDemoBody(
            state: state.value,
            update: { change in state.value = change(state.value) },
            hazeState: hazeState,
            onBack: onBack,
        )
    }
}
