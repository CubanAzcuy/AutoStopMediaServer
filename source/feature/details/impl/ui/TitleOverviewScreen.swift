import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Presentational only: an age-limited account's overview. The backdrop, then, low on the left: the
/// title art, the facts with the age badge, the description, the buttons (Play first, focused). OK
/// on the description opens all of it. A phone has it down the screen: `OverviewContent` and
/// `TitleBack` are the ones for the form now (the general ones beside this file, the phone's in the
/// folder `phone`; the build writes the choosers).
@Composable
public func TitleOverviewScreen(
    screen: Screen<TitleOverviewState, TitleOverviewEvent>,
    modifier: Modifier = .empty,
) {
    let hazeState = LocalHazeState.current
    let state = screen.state
    FollowsTitle(state.info?.title, info: state.info)
    TitlePage(
        hazeState: hazeState,
        title: state.info?.title,
        modifier: modifier,
        onBack: { screen.eventSink(.backClicked) },
    ) {
        OverviewBody(state, hazeState: hazeState, events: screen.eventSink)
    }
    if state.overviewOpen, let info = state.info {
        OverviewSheet(info, onDismiss: { screen.eventSink(.overviewShown(open: false)) })
    }
    TimeUpPopup(state.timeUp?.timeUpMessage, onOk: { screen.eventSink(.timeUpOk) })
}

/// The page once loaded, or why it isn't yet.
@Composable
private func OverviewBody(
    _ state: TitleOverviewState,
    hazeState: HazeState,
    events: EventSink<TitleOverviewEvent>,
) {
    if let info = state.info {
        OverviewContent(info, state: state, hazeState: hazeState, onEvent: { events($0) })
    } else if let error = state.error {
        TitleFailure(
            "Couldn't load: \(error)",
            hazeState: hazeState,
            onRetry: { events(.retryClicked) },
        )
    } else if let loading = state.loadingMessage {
        ScreenLoading(loading, hazeState: hazeState)
    }
}
