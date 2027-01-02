import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let searchTabKey = Int.min
private let wipeMillis = 420

/// State for `TabTray`: whether search is showing, and the query. Hoisted so the screen can close
/// search on Back:
///
///     let tray = rememberTabTrayState()
///     BackHandler(enabled: tray.isSearchActive) { tray.closeSearch() }
public final class TabTrayState {
    private let searchState: MutableState<Bool>
    private let queryState: MutableState<String>
    private let focusState = mutableStateOf(false)
    let focusRequester = FocusRequester()
    /// The tray's size as the tabs last measured it, which the search field fills. Saved with the
    /// rest: restored with search open, the tabs are never measured, and the field would be 0 x 0.
    /// Not state: written and read during layout only.
    var trayWidth: CGFloat = 0
    var trayHeight: CGFloat = 0

    public init(searchActive: Bool = false, query: String = "") {
        searchState = mutableStateOf(searchActive)
        queryState = mutableStateOf(query)
    }

    /// True while the search field is shown in place of the tabs.
    public var isSearchActive: Bool { searchState.value }
    /// The search text. Voice results land here too.
    public var query: String {
        get { queryState.value }
        set { queryState.value = newValue }
    }
    /// True while focus is anywhere in the tray (a tab, or the search field).
    public internal(set) var hasFocus: Bool {
        get { focusState.value }
        set { focusState.value = newValue }
    }

    public func openSearch() { searchState.value = true }
    public func closeSearch() { searchState.value = false }

    /// Moves focus to the tray, landing on the selected tab. E.g. Back from the content goes to the
    /// bar.
    public func requestFocus() { _ = focusRequester.requestFocus() }

    static let saver = listSaver(
        save: { (state: TabTrayState) in
            [
                state.searchState.value, state.queryState.value, Double(state.trayWidth),
                Double(state.trayHeight),
            ]
        },
        restore: { values in
            guard values.count == 4, let active = values[0] as? Bool,
                let query = values[1] as? String
            else { return nil }
            let state = TabTrayState(searchActive: active, query: query)
            state.trayWidth = CGFloat(values[2] as? Double ?? 0)
            state.trayHeight = CGFloat(values[3] as? Double ?? 0)
            return state
        },
    )
}

@Composable
public func rememberTabTrayState() -> TabTrayState {
    rememberSaveable(saver: TabTrayState.saver) { TabTrayState() }
}

/// Which end of the `TabTray` the Search tab sits at; the search field wipes in from that side.
public enum SearchPosition: Sendable { case start, end }

/// The glass tab tray with a Search tab at one end (`searchPosition`). Choosing Search wipes the
/// search field across the tray from that side; closing wipes it back. The tray keeps its size the
/// whole time: the field fills exactly the space the tabs took.
///
/// `tabs` are the content tabs only. The Search tab is added here. `onSearchActiveChange` says when
/// the search field opens (Search picked) or closes (focus left it while empty), so the screen can
/// follow. `onQueryChange` fires as the text changes; `onSearch` when it's submitted. `onMic` and
/// `listening` are the field's mic button, for whoever has voice input; `showsMic` false leaves it
/// out. `requestInitialFocus`: the tabs take the focus the first time. `solidBlur`: for a tray that
/// content scrolls under.
@Composable
public func TabTray(
    _ tabs: [Toggle],
    onTabSelected: @escaping (Toggle) -> Void,
    hazeState: HazeState,
    modifier: Modifier = .empty,
    state: TabTrayState? = nil,
    searchPosition: SearchPosition = .start,
    onSearchActiveChange: @escaping (Bool) -> Void = { _ in },
    onQueryChange: @escaping (String) -> Void = { _ in },
    onSearch: @escaping (String) -> Void = { _ in },
    onMic: @escaping () -> Void = {},
    listening: Bool = false,
    showsMic: Bool = true,
    requestInitialFocus: Bool = true,
    solidBlur: Bool = false,
) {
    let remembered = rememberTabTrayState()
    let tray = state ?? remembered
    let atEnd = searchPosition == .end
    let search = Toggle(label: "Search", key: searchTabKey, selected: false)
    let allTabs = atEnd ? tabs + [search] : [search] + tabs
    // The tabs take focus the first time the tray is shown, not on coming back to the screen.
    let tabsShownBefore = rememberSaveable { mutableStateOf(false) }
    let wipe = searchWipe(tray)
    let showTabs = remember { derivedStateOf { wipe.value < 1 } }
    let showSearch = remember { derivedStateOf { wipe.value > 0 } }

    let searchCalls = TraySearchCalls(
        onSearchActiveChange: onSearchActiveChange,
        onQueryChange: onQueryChange,
        onSearch: onSearch,
        onMic: onMic,
    )
    let framed = trayFrame(modifier, tray: tray, tabsShown: { showTabs.value })
    Box(framed, contentAlignment: .centerStart) {
        if showTabs.value {
            let tabsTakeFocus = rememberTabsTakeFocus(
                requestInitialFocus,
                shownBefore: tabsShownBefore.value,
                hasFocus: tray.hasFocus,
                onShown: { tabsShownBefore.value = true },
            )
            TrayTabs(
                allTabs,
                hazeState: hazeState,
                edge: TabsEdge(atEnd: atEnd, wipe: { wipe.value }),
                onSearchPicked: {
                    tray.openSearch()
                    onSearchActiveChange(true)
                },
                onTabSelected: onTabSelected,
                requestInitialFocus: tabsTakeFocus,
                solidBlur: solidBlur,
            )
        }
        if showSearch.value {
            TraySearchArea(
                tray,
                hazeState: hazeState,
                edge: TabsEdge(atEnd: atEnd, wipe: { wipe.value }),
                calls: searchCalls,
                listening: listening,
                showsMic: showsMic,
            )
        }
    }
}

/// As the tabs appear: the first time, or back from search with focus still in the tray (Back
/// closed it). Not when focus left the field, e.g. to the settings button.
@Composable
private func rememberTabsTakeFocus(
    _ asked: Bool,
    shownBefore: Bool,
    hasFocus: Bool,
    onShown: @escaping () -> Void,
) -> Bool {
    let takes = remember { (asked && !shownBefore) || hasFocus }
    LaunchedEffect(runOnce) { _ in onShown() }
    return takes
}

/// The tray as one focus group: requestFocus() enters it, and ToggleGroup's onEnter puts focus on
/// the selected tab.
private func trayFrame(_ base: Modifier, tray: TabTrayState, tabsShown: @escaping () -> Bool)
    -> Modifier
{
    base
        .focusRequester(tray.focusRequester)
        .onFocusChanged { tray.hasFocus = $0.hasFocus }
        .focusGroup()
        .then(keepsSize(tray, tabsShown: tabsShown))
}

/// How far the tray has turned into its search field. Kept as State and read only while drawing
/// (the clip edges); composition reads just the two flags made from it, which change at the start
/// and end of the wipe rather than on every frame.
@Composable
private func searchWipe(_ tray: TabTrayState) -> ReadState<Float> {
    animateFloatState(
        tray.isSearchActive ? 1 : 0,
        animationSpec: .tween(durationMillis: wipeMillis, easing: FastOutSlowInEasing),
    )
    .readOnly
}

/// Where the wipe edge is, and which end Search is at.
private struct TabsEdge {
    let atEnd: Bool
    let wipe: () -> Float
}

/// The tabs, which show only on the far side of the wipe edge (it moves away from Search's end).
@Composable
private func TrayTabs(
    _ tabs: [Toggle],
    hazeState: HazeState,
    edge: TabsEdge,
    onSearchPicked: @escaping () -> Void,
    onTabSelected: @escaping (Toggle) -> Void,
    requestInitialFocus: Bool,
    solidBlur: Bool,
) {
    Box(tabsClip(atEnd: edge.atEnd, wipe: edge.wipe)) {
        ToggleGroup(
            tabs,
            hazeState: hazeState,
            onClick: { toggle in
                if toggle.key == searchTabKey {
                    onSearchPicked()
                } else {
                    onTabSelected(toggle)
                }
            },
            requestInitialFocus: requestInitialFocus,
            solidBlur: solidBlur,
            inTray: true,
        )
    }
}

/// What the tray's search field reports.
private struct TraySearchCalls {
    let onSearchActiveChange: (Bool) -> Void
    let onQueryChange: (String) -> Void
    let onSearch: (String) -> Void
    let onMic: () -> Void
}

/// The search field shows only on Search's side of the wipe edge.
@Composable
private func TraySearchArea(
    _ tray: TabTrayState,
    hazeState: HazeState,
    edge: TabsEdge,
    calls: TraySearchCalls,
    listening: Bool,
    showsMic: Bool,
) {
    Box(
        Modifier.empty.matchParentSize().then(searchClip(atEnd: edge.atEnd, wipe: edge.wipe)),
        contentAlignment: .centerStart,
    ) {
        TraySearch(
            tray,
            hazeState: hazeState,
            calls: calls,
            listening: listening,
            showsMic: showsMic,
        )
    }
}

/// The search field in the tray's place.
@Composable
private func TraySearch(
    _ tray: TabTrayState,
    hazeState: HazeState,
    calls: TraySearchCalls,
    listening: Bool,
    showsMic: Bool,
) {
    HourGlassSearchField(
        hazeState: hazeState,
        query: tray.query,
        onQueryChange: { text in
            tray.query = text
            calls.onQueryChange(text)
        },
        // Same size as the tray's glass bar: the tray's area minus the room ToggleGroup keeps
        // around the bar. The field fills it.
        modifier: Modifier.empty.padding(
            horizontal: LocalWindowClass.current == .compact ? 0 : traySideRoom,
            vertical: 4,
        ),
        onVoiceClick: calls.onMic,
        onSubmit: calls.onSearch,
        startExpanded: true,
        onClose: {
            tray.closeSearch()
            calls.onSearchActiveChange(false)
        },
        listening: listening,
        expandedWidth: nil,
        height: nil,
        showsMic: showsMic,
    )
}

/// The size the tabs measure, kept for the tray once only the search field is in it.
private func keepsSize(_ tray: TabTrayState, tabsShown: @escaping () -> Bool) -> Modifier {
    Modifier.empty.layout { child, constraints in
        var measured = constraints
        let shown = tabsShown()
        if !shown {
            measured.minW = min(max(tray.trayWidth, constraints.minW), constraints.maxW)
            measured.minH = min(max(tray.trayHeight, constraints.minH), constraints.maxH)
        }
        let placeable = child.measure(measured)
        if shown {
            // The area stays this size once only the search field remains.
            tray.trayWidth = placeable.width
            tray.trayHeight = placeable.height
        }
        return SwiftMultiplatform.layout(placeable.width, placeable.height) { _ in
            placeable.place(x: 0, y: 0)
        }
    }
}

private func tabsClip(atEnd: Bool, wipe: @escaping () -> Float) -> Modifier {
    Modifier.empty.drawWithContent { draw in
        let edge = draw.size.width * CGFloat(wipe())
        if atEnd {
            draw.clipRect(right: draw.size.width - edge) { draw.drawContent() }
        } else {
            draw.clipRect(left: edge) { draw.drawContent() }
        }
    }
}

/// Only the wipe's edge is clipped, and only while wiping: once open, nothing is, so the voice glow
/// spills past every side.
private func searchClip(atEnd: Bool, wipe: @escaping () -> Float) -> Modifier {
    Modifier.empty.drawWithContent { draw in
        let bleed = draw.size.height
        let edge = draw.size.width * CGFloat(wipe())
        let open = wipe() >= 1
        if atEnd {
            draw.clipRect(
                left: open ? -bleed : draw.size.width - edge,
                top: -bleed,
                right: draw.size.width + bleed,
                bottom: draw.size.height + bleed,
            ) { draw.drawContent() }
        } else {
            draw.clipRect(
                left: -bleed,
                top: -bleed,
                right: open ? draw.size.width + bleed : edge,
                bottom: draw.size.height + bleed,
            ) { draw.drawContent() }
        }
    }
}
