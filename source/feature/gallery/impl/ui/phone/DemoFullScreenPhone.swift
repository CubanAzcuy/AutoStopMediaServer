import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// A demo whose content fills the screen, in the phone style: under a bar with the title and Back.
@Composable
func DemoFullScreenPhone(
    _ demo: Demo,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
    content: @escaping (CGFloat) -> Void,
) {
    Box(Modifier.empty.fillMaxSize()) {
        content(glassTopBarHeight())
        GlassTopBar(
            demo.title,
            hazeState: hazeState,
            modifier: Modifier.empty.align(.topCenter),
            start: {
                TopBarBackButton(hazeState: hazeState, onClick: onBack)
            },
        )
    }
}
