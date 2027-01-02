import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Board width as a fraction of the screen: 2x to 2.75x the original fifth.
private let boardSizes: [CGFloat] = [0.4, 0.45, 0.5, 0.55]

/// The board demo with the rows in the middle and the board in the corner: the TV style, and what
/// every form without its own version draws. Back is the remote's or the keyboard's here.
@Composable
func BoardDemoBody(
    state: BoardDemoState,
    update: @escaping Update<BoardDemoState>,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
) {
    let scroll = rememberScrollState()
    let first = remember { FocusRequester() }
    Box(Modifier.empty.fillMaxSize(), contentAlignment: .center) {
        BoxWithConstraints(Modifier.empty.fillMaxSize()) { constraints in
            Column(Modifier.empty.fillMaxSize().verticalScroll(scroll)) {
                Box(
                    Modifier.empty.fillMaxWidth().heightIn(min: constraints.maxHeight),
                    contentAlignment: .center,
                ) {
                    Column(
                        Modifier.empty.padding(24).focusRequester(first).focusGroup(),
                        spacing: 14,
                        horizontalAlignment: .center,
                    ) {
                        BoardOptions(
                            settings: state,
                            update: update,
                            hazeState: hazeState,
                            withSize: true,
                        )
                    }
                }
            }
        }
        // The loading board: bottom right, 32dp in, at the picked width (half the screen by
        // default).
        BoardShown(
            settings: state,
            hazeState: hazeState,
            modifier: Modifier.empty.align(.bottomEnd).padding(32)
                .fillMaxWidth(boardSizes[state.size]),
        )
    }
    LaunchedEffect(runOnce) { _ in _ = await first.requestWhenReady() }
}
