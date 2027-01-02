import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Presentational only (a `Screen` in: its state to draw, its sink for events): a movie's details
/// page. Loading shows the departure board; once loaded, the backdrop at the top right, the header
/// (title art, facts, overview, what will play, buttons) and the shelves; on a phone the backdrop
/// across the top and the same parts down the screen. Sheets (full overview, media info, an option
/// to pick) open over it in their own windows. `DetailsBody` and `TitleBack` are the ones for the
/// form now (the general ones beside this file, the phone's in the folder `phone`; the build writes
/// the choosers).
@Composable
public func MovieDetailsScreen(
    screen: Screen<MovieDetailsState, MovieDetailsEvent>,
    modifier: Modifier = .empty,
) {
    let hazeState = LocalHazeState.current
    let state = screen.state
    FollowsTitle(state.itemInfo?.title, info: state.itemInfo)
    // Over the loaded page, Back is the first thing in the focus order, above the header.
    TitlePage(
        hazeState: hazeState,
        title: state.itemInfo?.title,
        modifier: modifier,
        backFirst: state.itemInfo != nil,
        onBack: { screen.eventSink(.backClicked) },
    ) {
        DetailsOrStatus(state, hazeState: hazeState, events: screen.eventSink)
    }
    TimeUpPopup(state.timeUp?.timeUpMessage, onOk: { screen.eventSink(.timeUpOk) })
}

/// The page once loaded, or why it isn't yet.
@Composable
private func DetailsOrStatus(
    _ state: MovieDetailsState,
    hazeState: HazeState,
    events: EventSink<MovieDetailsEvent>,
) {
    if let info = state.itemInfo {
        DetailsContent(info, state: state, hazeState: hazeState, onEvent: { events($0) })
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

/// The loaded page: backdrop, the scrolling header and shelves, and whichever sheet is open.
@Composable
private func DetailsContent(
    _ info: MovieItemInfo,
    state: MovieDetailsState,
    hazeState: HazeState,
    onEvent: @escaping (MovieDetailsEvent) -> Void,
) {
    // Which setting's options are being picked (a chip opens it); the screen's own state.
    let picking = remember { mutableStateOf(PlaybackSetting?.none) }
    let onOpen = { (setting: PlaybackSetting) in picking.value = setting }
    let opener = remember { SheetOpener() }
    DetailsBody(
        info,
        state: state,
        hazeState: hazeState,
        opener: opener,
        onEvent: onEvent,
        onOpenPlayback: onOpen,
    )

    ReturnsFocus(opener, open: picking.value != nil || state.sheet != nil)
    if let setting = picking.value {
        PlaybackOptionsSheet(
            setting,
            state.playback,
            onSelect: { id in onEvent(.optionPicked(setting, id: id)) },
            onDismiss: { picking.value = nil },
        )
    }
    let onClose = { onEvent(.sheetClosed) }
    switch state.sheet {
        case nil: break
        case .overview: OverviewSheet(info, onDismiss: onClose)
        case .mediaInfo:
            MediaInfoSheet(state.playback, onDismiss: onClose) { setting in
                onClose()
                picking.value = setting
            }
        case .commonSense(let review): CommonSenseSheet(review, onDismiss: onClose)
        case .linkPage(let address, let notice):
            LinkPageSheet(
                address,
                notice: notice,
                onAddressChange: { onEvent(.linkAddressChanged($0)) },
                onLookUp: { onEvent(.linkLookUpClicked) },
                onClose: onClose,
            )
    }
}

/// What will play, in full; OK on a line opens its options (`onOpen`).
@Composable
private func MediaInfoSheet(
    _ playback: PlaybackChoices,
    onDismiss: @escaping () -> Void,
    onOpen: @escaping (PlaybackSetting) -> Void,
) {
    HourGlassSheet(onDismiss: onDismiss) {
        let focus = remember { FocusRequester() }
        BasicText(
            "Media info",
            style: LocalAppTypography.current.headlineSmall.copy(
                color: LocalGlassColors.current.onGlass
            ),
        )
        Spacer(Modifier.empty.height(16))
        PlaybackSummary(
            playback,
            onOpen: onOpen,
            modifier: Modifier.empty.focusRequester(focus).focusGroup(),
        )
        LaunchedEffect(runOnce) { _ in _ = await focus.requestWhenReady() }
    }
}
