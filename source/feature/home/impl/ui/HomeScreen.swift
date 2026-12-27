import CorePresenter
import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A stand-in until Home is drawn: loading, the error, or the shelves' titles.
@Composable
public func HomeScreen(screen: Screen<HomeState, HomeEvent>) {
    let hazeState = LocalHazeState.current
    let color = onBackgroundColor()
    let style = LocalAppTypography.current.titleLarge.copy(color: color)
    switch screen.state.stage {
    case .loading(let message):
        ScreenLoading(message, hazeState: hazeState)
    case .failed(let reason):
        ScreenError(reason)
    case .rows(_, let shelves):
        Column(Modifier.empty.fillMaxSize().safeDrawingPadding().padding(16), spacing: 12) {
            for shelf in shelves {
                key(shelf.title) { BasicText("\(shelf.title) (\(shelf.cards.count))", style: style) }
            }
        }
    case .grid(let cards):
        Column(Modifier.empty.fillMaxSize().safeDrawingPadding().padding(16), spacing: 12) {
            BasicText("\(cards.count) titles", style: style)
        }
    }
}
