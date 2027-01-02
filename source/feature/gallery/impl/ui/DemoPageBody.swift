import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// A demo's page under its header, the first control focused: the TV style, and what every form
/// without its own version draws.
@Composable
func DemoPageBody(
    _ demo: Demo,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
    spacing: CGFloat,
    overlay: @escaping () -> Void,
    content: @escaping () -> Void,
) {
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    let first = remember { FocusRequester() }
    Box(Modifier.empty.fillMaxSize()) {
        BackBar(hazeState: hazeState, onBack: onBack, modifier: Modifier.empty.zIndex(1))
        Column(Modifier.empty.fillMaxSize().windowInsetsPadding(.safeDrawing).padding(bottom: 16)) {
            ScreenHeader(demo.title, hint: demo.hint, top: 24, back: { BackButtonRoom() })
            BoxWithConstraints(Modifier.empty.fillMaxWidth().weight(1)) { constraints in
                Column(Modifier.empty.fillMaxSize().verticalScroll(scroll)) {
                    // In the middle while it fits.
                    Box(
                        Modifier.empty.fillMaxWidth().heightIn(min: constraints.maxHeight),
                        contentAlignment: .center,
                    ) {
                        Column(
                            Modifier.empty
                                .padding(horizontal: side, vertical: 12)
                                .focusRequester(first)
                                .focusGroup(),
                            spacing: spacing,
                            horizontalAlignment: .center,
                        ) {
                            content()
                        }
                    }
                }
            }
        }
        overlay()
    }
    LaunchedEffect(runOnce) { _ in _ = await first.requestWhenReady() }
}
