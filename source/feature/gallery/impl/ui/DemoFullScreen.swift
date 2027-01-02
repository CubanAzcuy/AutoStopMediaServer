import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// A demo whose content fills the screen and scrolls itself; `content` gets the room to leave at
/// its top. Under the demo's header: the TV style, and what every form without its own version
/// draws.
@Composable
func DemoFullScreen(
    _ demo: Demo,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
    content: @escaping (CGFloat) -> Void,
) {
    Box(Modifier.empty.fillMaxSize()) {
        BackBar(hazeState: hazeState, onBack: onBack, modifier: Modifier.empty.zIndex(1))
        Column(Modifier.empty.fillMaxSize().windowInsetsPadding(.safeDrawing)) {
            ScreenHeader(demo.title, hint: demo.hint, top: 24, back: { BackButtonRoom() })
            Box(Modifier.empty.fillMaxWidth().weight(1)) { content(8) }
        }
    }
}
