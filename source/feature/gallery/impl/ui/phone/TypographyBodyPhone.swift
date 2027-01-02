import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The menu's height.
private let menuHeight: CGFloat = 360

/// The playground in the phone style: a demo page with the menu, then the sample under it.
@Composable
func TypographyBodyPhone(
    state: TypographyState,
    update: @escaping Update<TypographyState>,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
) {
    DemoPage(.typography, hazeState: hazeState, onBack: onBack, spacing: 16) {
        TypePanel(
            state: state,
            update: update,
            hazeState: hazeState,
            modifier: Modifier.empty.fillMaxWidth().height(menuHeight),
        )
        TypeResult(state: state, hazeState: hazeState)
    }
}
