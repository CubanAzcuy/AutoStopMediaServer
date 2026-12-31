import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// How much of the width the description takes (the rest of the header uses all of it).
private let overviewWidth: CGFloat = 0.55

/// Presentational only (a `Screen` in: its state to draw, its sink for events): a movie's details page. Loading shows the departure board;
/// once loaded, the backdrop at the top right, the header (title art, facts, overview, what will play, buttons) and the shelves; on a phone
/// the backdrop across the top and the same parts down the screen. Sheets (full overview, media info, an option to pick) open over it in their
/// own windows.
@Composable
public func MovieDetailsScreen(screen: Screen<MovieDetailsState, MovieDetailsEvent>) {
    let hazeState = LocalHazeState.current
    let state = screen.state
    FollowsTitle(state.itemInfo?.title, info: state.itemInfo)
    let onBack = { screen.eventSink(.backClicked) }
    // The loaded page's Back stands at the head of the header.
    let headerBack: (() -> Void)? = state.itemInfo == nil ? nil : { PinnedDetailsBack(hazeState: hazeState, onClick: onBack) }
    TitlePage(hazeState: hazeState, headerBack: headerBack, onBack: onBack) {
        DetailsBody(state, hazeState: hazeState, events: screen.eventSink)
    }
    TimeUpPopup(state.timeUp?.timeUpMessage, onOk: { screen.eventSink(.timeUpOk) })
}

/// The page once loaded, or why it isn't yet.
@Composable
private func DetailsBody(_ state: MovieDetailsState, hazeState: HazeState, events: EventSink<MovieDetailsEvent>) {
    if let info = state.itemInfo {
        DetailsContent(info, state: state, hazeState: hazeState, onEvent: { events($0) })
    } else if let error = state.error {
        TitleFailure("Couldn't load: \(error)", hazeState: hazeState, onRetry: { events(.retryClicked) })
    } else if let loading = state.loadingMessage {
        ScreenLoading(loading, hazeState: hazeState)
    }
}

/// The loaded page: backdrop, the scrolling header and shelves, and whichever sheet is open.
@Composable
private func DetailsContent(_ info: MovieItemInfo, state: MovieDetailsState, hazeState: HazeState,
                            onEvent: @escaping (MovieDetailsEvent) -> Void) {
    // Which setting's options are being picked (a chip opens it); the screen's own state.
    let picking = remember { mutableStateOf(PlaybackSetting?.none) }
    let onOpen = { (setting: PlaybackSetting) in picking.value = setting }
    let opener = remember { SheetOpener() }
    if LocalLayoutStyle.current == .phone {
        PhoneDetailsList(info, state: state, hazeState: hazeState, onEvent: onEvent, onOpenPlayback: onOpen)
    } else {
        Box(Modifier.empty.fillMaxSize()) {
            TitleBackdrop(info.backdropUrl, modifier: Modifier.empty.align(.topEnd))
            DetailsList(info, state: state, hazeState: hazeState, opener: opener, onEvent: onEvent, onOpenPlayback: onOpen)
        }
    }

    ReturnsFocus(opener, open: picking.value != nil || state.sheet != nil)
    if let setting = picking.value {
        PlaybackOptionsSheet(setting, state.playback, onSelect: { id in onEvent(.optionPicked(setting, id: id)) },
                             onDismiss: { picking.value = nil })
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
        LinkPageSheet(address, notice: notice, onAddressChange: { onEvent(.linkAddressChanged($0)) },
                      onLookUp: { onEvent(.linkLookUpClicked) }, onClose: onClose)
    }
}

/// The header, then a row per shelf. Scrolls by section: focus anywhere in the header shows the page from the very top, focus in a shelf
/// scrolls the whole shelf (title, cards, captions) in.
@Composable
private func DetailsList(_ info: MovieItemInfo, state: MovieDetailsState, hazeState: HazeState, opener: SheetOpener,
                         onEvent: @escaping (MovieDetailsEvent) -> Void, onOpenPlayback: @escaping (PlaybackSetting) -> Void) {
    let listState = rememberLazyListState()
    let bottom = screenSidePadding() + WindowInsets.navigationBars.asPaddingValues().bottom
    // No automatic scrolling: each section scrolls itself into place when focused (scrollsTo).
    CompositionLocalProvider(LocalBringIntoViewSpec.provides(noScroll)) {
        LazyColumn(Modifier.empty.fillMaxSize(), state: listState,
                   contentPadding: EdgeInsets(left: 0, top: 0, right: 0, bottom: bottom)) { list in
            list.item(key: "header", contentType: "header") {
                Header(info, state: state, hazeState: hazeState, opener: opener, onEvent: onEvent, onOpenPlayback: onOpenPlayback,
                       modifier: Modifier.empty.scrollsTo(listState, index: 0))
            }
            list.itemsIndexed(state.shelves, key: { _, row in AnyHashable(row.shelf) },
                              contentType: { _, row in contentTypeOf(row.content) }) { index, row in
                Box(Modifier.empty.padding(top: 16).scrollsTo(listState, index: index + 1)) {
                    Shelf(row, onEvent: onEvent)
                }
            }
        }
    }
}

/// The phone's page: the same parts down the screen, what will play as lines (a row of chips doesn't fit), then the shelves.
@Composable
private func PhoneDetailsList(_ info: MovieItemInfo, state: MovieDetailsState, hazeState: HazeState,
                              onEvent: @escaping (MovieDetailsEvent) -> Void, onOpenPlayback: @escaping (PlaybackSetting) -> Void) {
    let side = screenSidePadding()
    let bottom = WindowInsets.navigationBars.asPaddingValues().bottom + 24
    let listState = rememberLazyListState()
    TopBarFollowsList(listState)
    LazyColumn(Modifier.empty.fillMaxSize(), state: listState, contentPadding: EdgeInsets(left: 0, top: 0, right: 0, bottom: bottom),
               verticalArrangement: .spacedBy(14)) { list in
        list.item(key: "title", contentType: "title") { PhoneTitle(info) }
        list.item(key: "facts", contentType: "facts") {
            Box(Modifier.empty.padding(horizontal: side)) {
                Facts(info, state: state, onEvent: onEvent)
            }
        }
        list.item(key: "buttons", contentType: "buttons") {
            Column(Modifier.empty.padding(horizontal: side), spacing: 10) {
                PhoneButtons(state.actions.buttons, hazeState: hazeState, onClick: { onEvent(.buttonClicked($0)) })
                Notice(state.actions.notice)
            }
        }
        if let overview = info.overview {
            list.item(key: "overview", contentType: "overview") {
                TitleDescription(overview, onShowAll: { onEvent(.overviewClicked) },
                                 modifier: Modifier.empty.padding(horizontal: side - 6).fillMaxWidth())
            }
        }
        if state.playback.hasPick {
            list.item(key: "playback", contentType: "playback") {
                PlaybackSummary(state.playback, onOpen: onOpenPlayback, modifier: Modifier.empty.padding(horizontal: side - 14))
            }
        }
        list.itemsIndexed(state.shelves, key: { _, row in AnyHashable(row.shelf) },
                          contentType: { _, row in contentTypeOf(row.content) }) { _, row in
            Shelf(row, onEvent: onEvent)
        }
    }
}

private func contentTypeOf(_ content: ShelfContent) -> String {
    switch content {
    case .people: "people"
    case .stills: "stills"
    case .titles: "titles"
    }
}

/// A shelf in the row made for what it holds: faces, stills, or title cards like Home's.
@Composable
private func Shelf(_ row: DetailsShelfRow, onEvent: @escaping (MovieDetailsEvent) -> Void) {
    let title = titleOf(row.shelf)
    switch row.content {
    case .people(let people):
        PeopleRow(title, people, onClick: { person in
            onEvent(.cardClicked(row.shelf, index: people.firstIndex(of: person) ?? 0, id: person.id))
        })
    case .stills(let stills):
        StillRow(title, stills, onClick: { still in
            onEvent(.cardClicked(row.shelf, index: stills.firstIndex(of: still) ?? 0, id: still.id))
        })
    case .titles(let titles):
        PosterShelf(title, titles, onClick: { onEvent(.itemClicked($0.id)) }, changesBackdrop: false)
    }
}

/// The top of the page: title art, facts, overview, what will play, buttons.
@Composable
private func Header(_ info: MovieItemInfo, state: MovieDetailsState, hazeState: HazeState, opener: SheetOpener,
                    onEvent: @escaping (MovieDetailsEvent) -> Void, onOpenPlayback: @escaping (PlaybackSetting) -> Void,
                    modifier: Modifier) {
    let facts = remember { FocusRequester() }
    let description = remember { FocusRequester() }
    let chips = remember { FocusRequester() }
    let edge = screenSidePadding()
    let top = detailsHeaderTop(edge: edge)
    // Only the description keeps to the left part of the screen (lines that long are hard to read); the facts, what will play and the buttons
    // spread across, so nothing gets squeezed.
    Column(modifier.padding(start: edge, top: top, end: edge, bottom: 24), spacing: 14) {
        HeaderBackSlot(columnStart: edge) { BackButtonRoom() }
        TitleArt(info.title, info.logoUrl)
        Facts(info, state: state, modifier: Modifier.empty.focusRequester(facts)) { event in
            opener.opening(facts)
            onEvent(event)
        }
        if let overview = info.overview {
            TitleDescription(overview, onShowAll: {
                opener.opening(description)
                onEvent(.overviewClicked)
            }, modifier: Modifier.empty.focusRequester(description).fillMaxWidth(overviewWidth))
        }
        // What will play: 4K HDR10 (HEVC)  🔈 English (DTS 5.1)  ▭ Off
        // A show has none (its episodes have the files).
        if state.playback.hasPick {
            PlaybackChips(state.playback, onOpen: { setting in
                opener.opening(chips)
                onOpenPlayback(setting)
            }, modifier: Modifier.empty.focusRequester(chips).focusGroup())
        }
        ActionButtons(state.actions.buttons, hazeState: hazeState, opener: opener, onClick: { onEvent(.buttonClicked($0)) })
        Notice(state.actions.notice)
    }
}

/// The space above the header's column. On a Mac the column begins at the window's top: Back stands on the line of the window's buttons.
@Composable
private func detailsHeaderTop(edge: CGFloat) -> CGFloat {
    let statusBar = WindowInsets.statusBars.asPaddingValues().top
    let below = windowButtonsInset().top
    return windowButtonsLine() == nil ? max(edge + statusBar, below) : 0
}

/// The header's Back, staying at the top while the page scrolls under it.
@Composable
private func PinnedDetailsBack(hazeState: HazeState, onClick: @escaping () -> Void) {
    let edge = screenSidePadding()
    let top = detailsHeaderTop(edge: edge)
    Box(Modifier.empty.windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal)).padding(start: edge, top: top)) {
        HeaderBackSlot(columnStart: edge) { GlassBackButton(hazeState: hazeState, onClick: onClick) }
    }
}

/// Focusable only when OK would open something: a review's breakdown, or (the owner) linking one.
@Composable
private func Facts(_ info: MovieItemInfo, state: MovieDetailsState, modifier: Modifier = .empty,
                   onEvent: @escaping (MovieDetailsEvent) -> Void) {
    if state.commonSense != nil || state.canLinkReview {
        FactsLine(info, review: state.commonSense, ownAge: state.ownAge, modifier: modifier, onCommonSense: { onEvent(.commonSenseClicked) })
    } else {
        FactsRow(info, review: state.commonSense, ownAge: state.ownAge)
    }
}

/// A short message after a button failed.
@Composable
private func Notice(_ notice: String?) {
    if let notice {
        BasicText(notice, style: LocalAppTypography.current.bodyMedium.copy(color: onBackgroundColor().copy(alpha: 0.8)))
    }
}

/// What will play, in full; OK on a line opens its options (`onOpen`).
@Composable
private func MediaInfoSheet(_ playback: PlaybackChoices, onDismiss: @escaping () -> Void, onOpen: @escaping (PlaybackSetting) -> Void) {
    HourGlassSheet(onDismiss: onDismiss) {
        let focus = remember { FocusRequester() }
        BasicText("Media info", style: LocalAppTypography.current.headlineSmall.copy(color: LocalGlassColors.current.onGlass))
        Spacer(Modifier.empty.height(16))
        PlaybackSummary(playback, onOpen: onOpen, modifier: Modifier.empty.focusRequester(focus).focusGroup())
        LaunchedEffect(true) { _ in _ = await focus.requestWhenReady() }
    }
}

private func titleOf(_ shelf: DetailsShelf) -> String {
    switch shelf {
    case .episodes: "Episodes"
    case .castAndCrew: "Cast & crew"
    case .chapters: "Chapters"
    case .extras: "Extras"
    case .moreLikeThis: "More like this"
    }
}
