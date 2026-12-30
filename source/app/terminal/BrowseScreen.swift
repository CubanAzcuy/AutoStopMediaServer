import CoreNavigation
import CorePresenter
import CoreUILogic
import FeatureLibraryApi
import FeatureLibraryImpl
import FeatureMainApi
import FeatureMainImpl
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// Signed in: the titles on the left, the selected title's page on the right, the find box at the bottom. Typing always goes to the box at
/// the bottom; the arrows belong to the list. A show opened from the list takes the left panel with its episodes.
@Composable
func BrowseScreen(_ parts: HourGlassParts, key: Main, navigator: any Navigator) {
    let kept = viewModel(BrowseKept.self) { BrowseKept(tab: BrowseTab(key.tab)) }
    let shell = remember { BrowseNavigator(kept: kept, outer: navigator) }
    let main = rememberPresenter { parts.main(Main(tab: BrowseTab(key.tab).mainTab)) }.present(navigator: shell)
    let tab = kept.tab.value
    let insideShow = kept.openShow(tab).value != nil
    // The shell hears which list shows, as from its own stack.
    LaunchedEffect(tab) { _ in main.eventSink(.tabShown(tab.mainTab)) }
    let toTab: (BrowseTab) -> Void = { main.eventSink(.tabSelected($0.mainTab)) }

    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth(), spacing: 2) {
            for each in BrowseTab.allCases {
                SwiftMultiplatformRuntime.key(each) { Text(each == tab ? "‹\(each.label)›" : " \(each.label) ", style: each == tab ? .bold : .dim) }
            }
            Spacer(Modifier.weight(1))
            if let account = main.state.account { Text("\(account.name) · \(account.serverName)", style: .dim, maxLines: 1) }
        }
        if main.state.session != nil {
            SwiftMultiplatformRuntime.key(tab) {
                CompositionLocalProvider(LocalViewModelStoreOwner.provides(kept.list(tab))) {
                    switch tab {
                    case .movies, .shows: LibraryTab(parts, tab: tab, kept: kept, navigator: shell, toTab: toTab)
                    case .search: SearchTab(parts, kept: kept, navigator: shell, toTab: toTab)
                    }
                }
            }
        } else {
            Box(Modifier.weight(1))
        }
        StatusLine(parts.notices, keys: browseKeys(tab, insideShow: insideShow))
    }
    Shortcut(.control("o"), "sign out") { main.eventSink(.signOutClicked) }
    Shortcut(.control("l"), "accounts") { main.eventSink(.switchAccountClicked) }
    QuitsOnSecondEscape(parts.notices)
}

private func browseKeys(_ tab: BrowseTab, insideShow: Bool) -> String {
    if insideShow { return "esc back · ↑↓ episode · enter play · ^T other way · ^F favourite · ^W watched · ^D ^U page" }
    let enter = switch tab {
    case .movies: "enter play"
    case .shows: "enter episodes · ^P play"
    case .search: "enter search, then open"
    }
    // ^T (play the other way) is on the title's page, with what it would do now: the line has no room for it.
    return "↑↓ title · tab \(tab.next.label) · \(enter) · ^F favourite · ^W watched · ^D ^U page · ^L who · ^O sign out"
}

/// Movies or Shows: the library's list, narrowed by the find box as its presenter does.
@Composable
private func LibraryTab(_ parts: HourGlassParts, tab: BrowseTab, kept: BrowseKept, navigator: any Navigator, toTab: @escaping (BrowseTab) -> Void) {
    let screen = rememberPresenter { parts.library(tab == .shows ? .shows : .movies) }.present(navigator: navigator)
    let state = screen.state
    var rows = BrowseRows(title: tab.label, nothing: state.find.isEmpty ? "Nothing here yet." : "Nothing matches “\(state.find)”.")
    switch state.stage {
    case .loading(let message): rows.waiting = "Loading \(message.destination)…"
    case .failed(let reason):
        rows.failure = reason
        rows.failureHint = "^R tries again"
    case .loaded(let cards, _): rows.cards = cards
    }
    let find = FindBox(text: state.find, placeholder: "type to find a title", onChange: { screen.eventSink(.findChanged($0)) })
    BrowsePanels(parts, tab: tab, kept: kept, rows: rows, find: find, navigator: navigator, toTab: toTab, opensEveryRow: tab == .shows) { event in
        guard event.key == .control("r") else { return false }
        screen.eventSink(.retryClicked)
        return true
    }
}
