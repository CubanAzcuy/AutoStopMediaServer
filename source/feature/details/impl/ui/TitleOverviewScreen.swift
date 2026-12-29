import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// How much of the width the description takes.
private let descriptionWidth: CGFloat = 0.55

/// Presentational only: an age-limited account's overview. The backdrop, then, low on the left: the title art, the facts with the age badge,
/// the description, the buttons (Play first, focused). OK on the description opens all of it. A phone has it down the screen.
@Composable
public func TitleOverviewScreen(screen: Screen<TitleOverviewState, TitleOverviewEvent>) {
    let hazeState = LocalHazeState.current
    let state = screen.state
    let phone = LocalLayoutStyle.current == .phone
    FollowsTitle(state.info?.title, info: state.info)
    let topBarScroll = remember { TopBarScroll() }
    CompositionLocalProvider(LocalTopBarScroll.provides(topBarScroll)) {
        Box(Modifier.empty.fillMaxSize()) {
            Box(Modifier.empty.fillMaxSize()
                .glassSource(hazeState, zIndex: 1)
                .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))) {
                if let info = state.info {
                    if phone {
                        PhoneOverview(info, state: state, hazeState: hazeState, onEvent: { screen.eventSink($0) })
                    } else {
                        OverviewContent(info, state: state, hazeState: hazeState, onEvent: { screen.eventSink($0) })
                    }
                } else if let error = state.error {
                    TitleFailure("Couldn't load: \(error)", hazeState: hazeState, onRetry: { screen.eventSink(.retryClicked) })
                } else if let loading = state.loadingMessage {
                    ScreenLoading(loading, hazeState: hazeState)
                }
            }
            if phone {
                PhoneBackBar(hazeState: hazeState, onBack: { screen.eventSink(.backClicked) }, modifier: Modifier.empty.align(.topCenter))
            } else {
                CornerBackButton(hazeState: hazeState, onClick: { screen.eventSink(.backClicked) })
            }
        }
    }
    if state.overviewOpen, let info = state.info {
        OverviewSheet(info, onDismiss: { screen.eventSink(.overviewShown(open: false)) })
    }
    TimeUpPopup(state.timeUp?.timeUpMessage, onOk: { screen.eventSink(.timeUpOk) })
}

@Composable
private func OverviewContent(_ info: MovieItemInfo, state: TitleOverviewState, hazeState: HazeState,
                             onEvent: @escaping (TitleOverviewEvent) -> Void) {
    let edge = screenSidePadding()
    let bottom = WindowInsets.navigationBars.asPaddingValues().bottom
    let opener = remember { SheetOpener() }
    let description = remember { FocusRequester() }
    ReturnsFocus(opener, open: state.overviewOpen)
    Box(Modifier.empty.fillMaxSize()) {
        TitleBackdrop(info.backdropUrl, modifier: Modifier.empty.align(.topEnd))
        Column(Modifier.empty.align(.bottomStart).padding(start: edge, end: edge, bottom: edge + 8 + bottom), spacing: 14) {
            TitleArt(info.title, info.logoUrl)
            // Not focusable here: no breakdown or linking from a sub account.
            FactsRow(info, review: state.review, ownAge: state.ownAge)
            if let overview = info.overview {
                TitleDescription(overview, onShowAll: {
                    opener.opening(description)
                    onEvent(.overviewShown(open: true))
                }, modifier: Modifier.empty.focusRequester(description).fillMaxWidth(descriptionWidth))
            }
            ActionButtons(state.buttons, hazeState: hazeState, opener: opener, onClick: { onEvent(.buttonClicked($0)) })
            TimeNote(state.timeNote)
        }
    }
}

@Composable
private func PhoneOverview(_ info: MovieItemInfo, state: TitleOverviewState, hazeState: HazeState,
                           onEvent: @escaping (TitleOverviewEvent) -> Void) {
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    TopBarFollowsColumn(scroll)
    Column(Modifier.empty.fillMaxSize().verticalScroll(scroll), spacing: 14) {
        PhoneTitle(info)
        Box(Modifier.empty.padding(horizontal: side)) { FactsRow(info, review: state.review, ownAge: state.ownAge) }
        Column(Modifier.empty.padding(horizontal: side), spacing: 10) {
            PhoneButtons(state.buttons, hazeState: hazeState, onClick: { onEvent(.buttonClicked($0)) })
            TimeNote(state.timeNote)
        }
        if let overview = info.overview {
            TitleDescription(overview, onShowAll: { onEvent(.overviewShown(open: true)) },
                             modifier: Modifier.empty.padding(horizontal: side - 6).fillMaxWidth())
        }
        Spacer(Modifier.empty.navigationBarsPadding().height(24))
    }
}

@Composable
private func TimeNote(_ note: String?) {
    if let note {
        BasicText(note, style: LocalAppTypography.current.titleMedium.copy(color: onBackgroundColor()))
    }
}
