import CorePresenter
import CoreUI
import CoreUILogic
import FeatureMainApi
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The find field with the room around it.

/// Presentational only: the Movies or the Shows tab's content, under the shell's bar. A VHS shelf
/// wall in the TV style, posters in the phone style.
///
/// To jump quickly: in the phone style a find field under the bar and a thumb's A–Z rail; in the TV
/// style type-ahead on a keyboard, and, where there is no remote, a find field (Ctrl or Cmd with F,
/// or "/", goes to it). `LibraryGrid` is the one for the form now (the general one beside this
/// file, the phone's in the folder `phone`; the build writes the chooser).
/// composelint:ignore ModifierMissing - a whole screen
@Composable
public func LibraryScreen(screen: Screen<LibraryState, LibraryEvent>, type: LibraryType) {
    let hazeState = LocalHazeState.current
    let phone = LocalLayoutStyle.current == .phone
    Box(Modifier.empty.fillMaxSize()) {
        switch screen.state.stage {
            case .loading(let message):
                // Its own insets take care of the navigation bar; this clears the tab bar above
                // that.
                ScreenLoading(
                    message,
                    hazeState: hazeState,
                    modifier: phone
                        ? Modifier.empty.padding(
                            bottom: glassTabBarHeight() - navigationBarHeight()
                        ) : .empty,
                )
            case .failed(let reason):
                LibraryFailure(
                    reason: "Couldn't load \(nameOf(type)): \(reason)",
                    onRetry: { screen.eventSink(.retryClicked) },
                )
            case .loaded(let cards, let letters):
                if cards.isEmpty && screen.state.find.isEmpty {
                    ScreenError("No \(nameOf(type).lowercased()) here yet.")
                } else {
                    LibraryGrid(
                        cards: cards,
                        letters: letters,
                        type: type,
                        find: screen.state.find,
                        jump: screen.state.jump,
                        onEvent: { screen.eventSink($0) },
                    )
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

/// Why the titles didn't load, and another try.
@Composable
private func LibraryFailure(reason: String, onRetry: @escaping () -> Void) {
    let hazeState = LocalHazeState.current
    let retry = remember { FocusRequester() }
    let remote = LocalInputStyle.current == .remote
    Column(
        Modifier.empty.fillMaxSize(),
        verticalArrangement: .spacedBy(16, alignment: VAlign.center),
        horizontalAlignment: .center,
    ) {
        ScreenError(reason, modifier: Modifier.empty.height(160))
        HourGlassButton(
            "Retry",
            hazeState: hazeState,
            onClick: onRetry,
            modifier: Modifier.empty.focusRequester(retry),
        )
    }
    LaunchedEffect(remote) { _ in
        if remote { _ = await retry.requestWhenReady() }
    }
}

@Composable
private func navigationBarHeight() -> CGFloat {
    WindowInsets.navigationBars.asPaddingValues().bottom
}
