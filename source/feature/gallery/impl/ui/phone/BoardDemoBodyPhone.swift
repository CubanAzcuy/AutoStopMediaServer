import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The board demo in the phone style: a demo page with the rows, then the board, the screen wide.
@Composable
func BoardDemoBodyPhone(
    state: BoardDemoState,
    update: @escaping Update<BoardDemoState>,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
) {
    DemoPage(.departureBoard, hazeState: hazeState, onBack: onBack, spacing: 14) {
        BoardOptions(settings: state, update: update, hazeState: hazeState, withSize: false)
        BoardShown(
            settings: state,
            hazeState: hazeState,
            modifier: Modifier.empty.fillMaxWidth(),
        )
    }
}
