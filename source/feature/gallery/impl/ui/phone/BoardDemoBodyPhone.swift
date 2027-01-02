import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The board demo in the phone style: a demo page with the rows, then the board, the screen wide.
@Composable
func BoardDemoBodyPhone(
    state: MutableState<BoardDemoState>,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
) {
    DemoPage(.departureBoard, hazeState: hazeState, onBack: onBack, spacing: 14) {
        BoardOptions(state: state, hazeState: hazeState, withSize: false)
        BoardShown(
            settings: state.value,
            hazeState: hazeState,
            modifier: Modifier.empty.fillMaxWidth(),
        )
    }
}
