import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The menu's width.
private let menuWidth: CGFloat = 270

/// The playground with the menu at the side and the sample beside it: the TV style, and what every
/// form without its own version draws. Back is the remote's or the keyboard's here.
@Composable
func TypographyBody(
    state: TypographyState,
    update: @escaping Update<TypographyState>,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
) {
    let scroll = rememberScrollState()
    Row(
        Modifier.empty.fillMaxSize().windowInsetsPadding(.safeDrawing)
            .padding(horizontal: screenSidePadding(), vertical: 27),
        spacing: 20,
    ) {
        TypePanel(
            state: state,
            update: update,
            hazeState: hazeState,
            modifier: Modifier.empty.width(menuWidth).fillMaxHeight(),
        )
        Box(Modifier.empty.weight(1).fillMaxHeight(), contentAlignment: .centerStart) {
            Column(Modifier.empty.verticalScroll(scroll)) {
                TypeResult(state: state, hazeState: hazeState)
            }
        }
    }
}
