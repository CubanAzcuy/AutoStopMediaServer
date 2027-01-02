import SwiftMultiplatform
import SwiftMultiplatformGlass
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
            TrayTabs(
                withSearch(tabs, atEnd: atEnd),
                tray: tray,
                hazeState: hazeState,
                edge: TabsEdge(atEnd: atEnd, wipe: { wipe.value }),
                requestInitialFocus: requestInitialFocus,
                shownBefore: tabsShownBefore.value,
                onShown: { tabsShownBefore.value = true },
                calls: searchCalls,
                onTabSelected: onTabSelected,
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

private func withSearch(_ tabs: [Toggle], atEnd: Bool) -> [Toggle] {
    let search = Toggle(label: "Search", key: searchTabKey, selected: false)
    return atEnd ? tabs + [search] : [search] + tabs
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
struct TabsEdge {
    let atEnd: Bool
    let wipe: () -> Float
}

/// The tabs, which show only on the far side of the wipe edge (it moves away from Search's end).
@Composable
private func TrayTabs(
    _ tabs: [Toggle],
    tray: TabTrayState,
    hazeState: HazeState,
    edge: TabsEdge,
    requestInitialFocus: Bool,
    shownBefore: Bool,
    onShown: @escaping () -> Void,
    calls: TraySearchCalls,
    onTabSelected: @escaping (Toggle) -> Void,
    solidBlur: Bool,
) {
    // The first time, or back from search with focus still in the tray (Back closed it). Not when
    // focus left the field, e.g. to the settings button.
    let takesFocus = remember { (requestInitialFocus && !shownBefore) || tray.hasFocus }
    LaunchedEffect(runOnce) { _ in onShown() }
    Box(tabsClip(atEnd: edge.atEnd, wipe: edge.wipe)) {
        ToggleGroup(
            tabs,
            hazeState: hazeState,
            onClick: { toggle in
                if toggle.key == searchTabKey {
                    tray.openSearch()
                    calls.onSearchActiveChange(true)
                } else {
                    onTabSelected(toggle)
                }
            },
            requestInitialFocus: takesFocus,
            solidBlur: solidBlur,
            inTray: true,
        )
    }
}
