import CorePresenter
import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A stand-in until the grid is drawn: loading, the error, or how many titles there are.
@Composable
public func LibraryScreen(screen: Screen<LibraryState, LibraryEvent>) {
    let hazeState = LocalHazeState.current
    let color = onBackgroundColor()
    switch screen.state.stage {
    case .loading(let message):
        ScreenLoading(message, hazeState: hazeState)
    case .failed(let reason):
        ScreenError(reason)
    case .loaded(let cards, _):
        Box(Modifier.empty.fillMaxSize(), contentAlignment: .center) {
            BasicText("\(cards.count) titles", style: LocalAppTypography.current.titleLarge.copy(color: color))
        }
    }
}
