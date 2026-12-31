import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Presentational only: an age-limited account's overview. The backdrop, then, low on the left: the title art, the facts with the age badge,
/// the description, the buttons (Play first, focused). OK on the description opens all of it. A phone has it down the screen:
/// `OverviewContent` and `TitleBack` are the ones for the form now (the general ones beside this file, the phone's in the folder `phone`;
/// the build writes the choosers).
@Composable
public func TitleOverviewScreen(screen: Screen<TitleOverviewState, TitleOverviewEvent>) {
    let hazeState = LocalHazeState.current
    let state = screen.state
    FollowsTitle(state.info?.title, info: state.info)
    let topBarScroll = remember { TopBarScroll() }
    CompositionLocalProvider(LocalTopBarScroll.provides(topBarScroll)) {
        Box(Modifier.empty.fillMaxSize()) {
            Box(Modifier.empty.fillMaxSize()
                .glassSource(hazeState, zIndex: 1)
                .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))) {
                if let info = state.info {
                    OverviewContent(info, state: state, hazeState: hazeState, onEvent: { screen.eventSink($0) })
                } else if let error = state.error {
                    TitleFailure("Couldn't load: \(error)", hazeState: hazeState, onRetry: { screen.eventSink(.retryClicked) })
                } else if let loading = state.loadingMessage {
                    ScreenLoading(loading, hazeState: hazeState)
                }
            }
            TitleBack(hazeState: hazeState, pageHasBack: false, onBack: { screen.eventSink(.backClicked) })
        }
    }
    if state.overviewOpen, let info = state.info {
        OverviewSheet(info, onDismiss: { screen.eventSink(.overviewShown(open: false)) })
    }
    TimeUpPopup(state.timeUp?.timeUpMessage, onOk: { screen.eventSink(.timeUpOk) })
}
