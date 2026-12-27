import CorePresenter
import CoreUI
import CoreUILogic
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Presentational only: the Movies or the Shows tab's content, under the shell's bar. A VHS shelf wall in the TV style, posters in the phone style.
@Composable
public func LibraryScreen(screen: Screen<LibraryState, LibraryEvent>, type: LibraryType) {
    let hazeState = LocalHazeState.current
    let phone = LocalLayoutStyle.current == .phone
    Box(Modifier.empty.fillMaxSize()) {
        switch screen.state.stage {
        case .loading(let message):
            // Its own insets take care of the navigation bar; this clears the tab bar above that.
            ScreenLoading(message, hazeState: hazeState,
                          modifier: phone ? Modifier.empty.padding(bottom: glassTabBarHeight() - navigationBarHeight()) : .empty)
        case .failed(let reason):
            LibraryFailure(reason: "Couldn't load \(nameOf(type)): \(reason)", onRetry: { screen.eventSink(.retryClicked) })
        case .loaded(let cards, let letters):
            if cards.isEmpty {
                ScreenError("No \(nameOf(type).lowercased()) here yet.")
            } else {
                LibraryGrid(cards: cards, onClick: { screen.eventSink(.itemClicked($0.id)) }, letters: letters)
            }
        }
    }
}

private func nameOf(_ type: LibraryType) -> String {
    switch type {
    case .movies: "Movies"
    case .shows: "Shows"
    }
}

/// The titles, scrolling behind the shell's bars: a wall of VHS tapes with the A–Z rail in the TV style, posters three across in the
/// phone style.
@Composable
private func LibraryGrid(cards: [ShelfCard], onClick: @escaping (ShelfCard) -> Void, letters: LetterIndex) {
    if LocalLayoutStyle.current == .phone {
        let side = screenSidePadding()
        // Focus stays on the tray when the tab is picked there, so the grid doesn't take it.
        PosterGrid(cards, onClick: onClick,
                   contentPadding: EdgeInsets(left: side, top: glassTopBarHeight(), right: side, bottom: glassTabBarHeight()),
                   focusFirst: false)
    } else {
        VhsWall(cards, letters: letters, onClick: onClick, modifier: Modifier.empty.fillMaxSize(),
                topInset: tabBarHeight(), bottomInset: navigationBarHeight())
    }
}

/// Why the titles didn't load, and another try.
@Composable
private func LibraryFailure(reason: String, onRetry: @escaping () -> Void) {
    let hazeState = LocalHazeState.current
    let retry = remember { FocusRequester() }
    let remote = LocalInputStyle.current == .remote
    Column(Modifier.empty.fillMaxSize(), verticalArrangement: .spacedBy(16, alignment: VAlign.center), horizontalAlignment: .center) {
        ScreenError(reason, modifier: Modifier.empty.height(160))
        HourGlassButton("Retry", hazeState: hazeState, onClick: onRetry, modifier: Modifier.empty.focusRequester(retry))
    }
    LaunchedEffect(remote) { _ in
        if remote { _ = await retry.requestWhenReady() }
    }
}

@Composable
private func navigationBarHeight() -> CGFloat {
    WindowInsets.navigationBars.asPaddingValues().bottom
}
