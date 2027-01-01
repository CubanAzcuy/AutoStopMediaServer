import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let lineWidth: CGFloat = 720
private let televisionStartPadding: CGFloat = 96
private let searchWidth: CGFloat = 360
/// Above the title: no top bar in the TV style here, so less than a usual screen.
private let headerTop: CGFloat = 32
private let hint = "Pick any title to add or fix its review, or to set its age yourself"
private let emptyLibrary = "Your movies and shows show here after a sync"

/// Where the A–Z rail asked the list to go (`number` counts the asks, so the same letter jumps again).
private struct Jump: Hashable {
    var index = 0
    var number = 0
}

/// Presentational only: Sync now, the titles not found, every title; the sheets over them.
@Composable
public func CommonSenseScreen(screen: Screen<CommonSenseState, CommonSenseEvent>) {
    let state = screen.state
    BackHandler { screen.eventSink(.backPressed) }
    GeometricBackground(palette: .purple) { hazeState in
        if LocalLayoutStyle.current == .phone {
            ProvideTopBarScroll {
                PhoneCommonSense(state, hazeState: hazeState, onEvent: { screen.eventSink($0) })
            }
        } else {
            WideCommonSense(state, hazeState: hazeState, onEvent: { screen.eventSink($0) })
        }
    }
    if let sheet = state.titleSheet {
        TitleActionsSheet(sheet, onEvent: { screen.eventSink($0) })
    }
    if let picker = state.agePicker {
        OwnAgeSheet(picker, onEvent: { screen.eventSink($0) })
    }
    if let sheet = state.linkSheet {
        AddressSheet(title: sheet.title, message: "Find its review on commonsensemedia.org and enter the address.", address: sheet.address,
                     label: "Review address", submitLabel: "Look up", notice: sheet.notice,
                     onAddressChange: { screen.eventSink(.addressChanged($0)) },
                     onSubmit: { screen.eventSink(.lookUpClicked) },
                     onDismiss: { screen.eventSink(.sheetClosed) })
    }
}

/// The list's place of the first of every title: after `leading` lines, Sync now, Couldn't find, and its heading.
private func allTitlesStart(_ state: CommonSenseState, leading: Int) -> Int {
    leading + 1 + (state.couldNotFind.isEmpty ? 0 : 1 + state.couldNotFind.count) + 1
}

@Composable
private func WideCommonSense(_ state: CommonSenseState, hazeState: HazeState, onEvent: @escaping (CommonSenseEvent) -> Void) {
    let start = LocalDeviceKind.current == .tv ? televisionStartPadding : screenSidePadding()
    let listState = rememberLazyListState()
    let jump = remember { mutableStateOf(Jump()) }
    let first = remember { FocusRequester() }
    let remote = LocalInputStyle.current == .remote
    let asked = jump.value
    LaunchedEffect(asked) { _ in
        if asked.number > 0 { listState.scrollToItem(asked.index) }
    }
    LaunchedEffect(state.loading) { _ in
        if remote && !state.loading { _ = await first.requestWhenReady() }
    }
    BackBar(hazeState: hazeState, onBack: { onEvent(.backPressed) }, modifier: Modifier.empty.zIndex(1))
    Row(Modifier.empty.fillMaxSize().safeDrawingPadding()) {
        Column(Modifier.empty.weight(1)) {
            ScreenHeader("Common Sense", hint: state.notice ?? hint, top: headerTop, back: { BackButtonRoom() })
            Row(Modifier.empty.padding(start: start, top: 8, end: 24), horizontalArrangement: .spacedBy(12), verticalAlignment: .center) {
                FindField(value: state.query, onValueChange: { onEvent(.queryChanged($0)) }, placeholder: "Search titles", hazeState: hazeState,
                          modifier: Modifier.empty.width(searchWidth))
                KindFilter(state.kind, hazeState: hazeState, onEvent: onEvent)
            }
            if !state.loading {
                LazyColumn(Modifier.empty.fillMaxSize(), state: listState,
                           contentPadding: EdgeInsets(left: start, top: 8, right: 24, bottom: 48), verticalArrangement: .spacedBy(8)) { list in
                    titleItems(list, state: state, lineModifier: Modifier.empty.width(lineWidth), first: first, onEvent: onEvent)
                }
            }
        }
        // The whole height of the screen, beside everything.
        if !state.allTitles.isEmpty {
            LetterRail(state.letters, onJump: { index in
                jump.value = Jump(index: allTitlesStart(state, leading: 0) + index, number: jump.value.number + 1)
            }, modifier: Modifier.empty.padding(top: 24, end: 24, bottom: 24))
        }
    }
}

@Composable
private func PhoneCommonSense(_ state: CommonSenseState, hazeState: HazeState, onEvent: @escaping (CommonSenseEvent) -> Void) {
    let side = screenSidePadding()
    let top = glassTopBarHeight()
    let bottom = WindowInsets.navigationBars.asPaddingValues().bottom + 24
    let listState = rememberLazyListState()
    let jump = remember { mutableStateOf(Jump()) }
    let first = remember { FocusRequester() }
    let asked = jump.value
    LaunchedEffect(asked) { _ in
        if asked.number > 0 { listState.scrollToItem(asked.index) }
    }
    TopBarFollowsList(listState)
    // The page starts under the platform's bar, where it has one: this takes it back up, so the title stands once.
    Box(underPlatformTopBar().fillMaxSize()) {
        Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1).windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))) {
            if !state.loading {
                let railRoom = state.allTitles.isEmpty ? side : thumbRailWidth + 4
                LazyColumn(Modifier.empty.fillMaxSize(), state: listState,
                           contentPadding: EdgeInsets(left: side, top: top, right: railRoom, bottom: bottom),
                           verticalArrangement: .spacedBy(8)) { list in
                    list.item(key: "find", contentType: "find") {
                        Column(Modifier.empty.fillMaxWidth(), spacing: 10) {
                            OnBackgroundText(state.notice ?? hint, ink: rememberOnBackgroundColor(), style: LocalAppTypography.current.bodyMedium,
                                             alpha: 0.8)
                            FindField(value: state.query, onValueChange: { onEvent(.queryChanged($0)) }, placeholder: "Search titles",
                                      hazeState: hazeState, modifier: Modifier.empty.fillMaxWidth())
                            KindFilter(state.kind, hazeState: hazeState, onEvent: onEvent)
                        }
                    }
                    titleItems(list, state: state, lineModifier: Modifier.empty.fillMaxWidth(), first: first, onEvent: onEvent)
                }
                if !state.allTitles.isEmpty {
                    ThumbLetterRail(state.letters, onJump: { index in
                        jump.value = Jump(index: allTitlesStart(state, leading: 1) + index, number: jump.value.number + 1)
                    }, modifier: Modifier.empty.align(.centerEnd).padding(top: top, bottom: bottom))
                }
            }
        }
        GlassTopBar("Common Sense", hazeState: hazeState, modifier: Modifier.empty.align(.topCenter), start: {
            TopBarBackButton(hazeState: hazeState, onClick: { onEvent(.backPressed) })
        })
    }
}

/// All / Movies / Shows.
@Composable
private func KindFilter(_ picked: TitleKind, hazeState: HazeState, onEvent: @escaping (CommonSenseEvent) -> Void) {
    let kinds = TitleKind.allCases
    ToggleGroup(kinds.enumerated().map { index, kind in Toggle(label: kind.label, key: index, selected: kind == picked) },
                hazeState: hazeState, onClick: { onEvent(.kindPicked(kinds[$0.key])) })
}

/// Sync now, the titles not found, then every title.
private func titleItems(_ list: LazyListScope, state: CommonSenseState, lineModifier: Modifier, first: FocusRequester,
                        onEvent: @escaping (CommonSenseEvent) -> Void) {
    list.item(key: "sync", contentType: "line") {
        Line("Sync now", detail: state.syncDetail, onClick: { onEvent(.syncClicked) }, modifier: lineModifier.focusRequester(first))
    }
    titleSection(list, section: "not-found", heading: "Couldn't find (\(state.couldNotFind.count))", titles: state.couldNotFind,
                 lineModifier: lineModifier, onEvent: onEvent)
    if state.allTitles.isEmpty {
        let empty = state.query.allSatisfy(\.isWhitespace) ? emptyLibrary : "Nothing matches \"\(state.query)\""
        list.item(key: "empty", contentType: "heading") { Heading(empty) }
    } else {
        titleSection(list, section: "all", heading: "Every title (\(state.allTitles.count))", titles: state.allTitles,
                     lineModifier: lineModifier, onEvent: onEvent)
    }
}

/// A heading and its titles (nothing when there are none). Keys are prefixed with `section`: a title can be in two.
private func titleSection(_ list: LazyListScope, section: String, heading: String, titles: [TitleLine], lineModifier: Modifier,
                          onEvent: @escaping (CommonSenseEvent) -> Void) {
    if titles.isEmpty { return }
    list.item(key: "\(section)-heading", contentType: "heading") { Heading(heading) }
    list.itemsIndexed(titles, key: { _, line in "\(section)-\(line.itemId)" }, contentType: { _, _ in "line" }) { _, line in
        Line(line.title, detail: line.detail, age: line.age, isOwnAge: line.isOwnAge, onClick: { onEvent(.titleClicked(line.itemId)) },
             modifier: lineModifier)
    }
}

@Composable
private func Heading(_ text: String) {
    OnBackgroundText(text, ink: rememberOnBackgroundColor(), style: LocalAppTypography.current.titleMedium,
                     modifier: Modifier.empty.padding(start: 4, top: 16), alpha: 0.8)
}

/// One line: `label` over `detail`, and the badge with `age` at the end when it has one (red when it's your own).
@Composable
private func Line(_ label: String, detail: String?, age: Int? = nil, isOwnAge: Bool = false, onClick: @escaping () -> Void,
                  modifier: Modifier) {
    HourGlassRow(onClick: onClick, modifier: modifier) { ink in
        let typography = LocalAppTypography.current
        Row(Modifier.empty.fillMaxWidth(), verticalAlignment: .center) {
            Column(Modifier.empty.weight(1), spacing: 4) {
                BasicText(label, style: typography.titleMedium.copy(color: ink), overflow: .ellipsis, maxLines: 1)
                if let detail {
                    BasicText(detail, style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.8)), overflow: .ellipsis, maxLines: 2)
                }
            }
            if let age {
                Row(Modifier.empty.padding(start: 12), horizontalArrangement: .spacedBy(6), verticalAlignment: .center) {
                    CommonSenseMark(checkColor: ink, ringColor: isOwnAge ? ownAgeRed : commonSenseGreen)
                    BasicText("\(age)+", style: typography.titleMedium.copy(color: ink))
                }
            }
        }
    }
}

/// The title, the age in use, and what can be done (each a line; the first focused).
@Composable
private func TitleActionsSheet(_ sheet: TitleSheet, onEvent: @escaping (CommonSenseEvent) -> Void) {
    HourGlassSheet(onDismiss: { onEvent(.sheetClosed) }) {
        let ink = LocalGlassColors.current.onGlass
        let typography = LocalAppTypography.current
        let first = remember { FocusRequester() }
        BasicText(sheet.title, style: typography.headlineSmall.copy(color: ink))
        BasicText(sheet.summary, style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.85)))
        Spacer(Modifier.empty.height(16))
        Column(spacing: 4) {
            for (index, action) in sheet.actions.enumerated() {
                key(action.label) {
                    ChoiceLine(name: nil, value: action.label, detail: nil, onClick: { onEvent(action.onOk) },
                               modifier: index == 0 ? Modifier.empty.focusRequester(first) : .empty)
                }
            }
        }
        LaunchedEffect(true) { _ in _ = await first.requestWhenReady() }
    }
}

/// The ages to set by hand, the one set now ticked and focused.
@Composable
private func OwnAgeSheet(_ picker: OwnAgePicker, onEvent: @escaping (CommonSenseEvent) -> Void) {
    HourGlassSheet(onDismiss: { onEvent(.sheetClosed) }) {
        let focus = remember { FocusRequester() }
        BasicText(picker.title, style: LocalAppTypography.current.headlineSmall.copy(color: LocalGlassColors.current.onGlass))
        Spacer(Modifier.empty.height(16))
        let focusAge = picker.selected ?? picker.ages.first
        Column(spacing: 4) {
            for age in picker.ages {
                key(age) {
                    ChoiceLine(name: nil, value: "\(age)+", detail: nil, onClick: { onEvent(.agePicked(age)) },
                               modifier: age == focusAge ? Modifier.empty.focusRequester(focus) : .empty, picked: age == picker.selected)
                }
            }
        }
        LaunchedEffect(true) { _ in _ = await focus.requestWhenReady() }
    }
}
