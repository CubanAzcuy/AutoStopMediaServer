import CoreNavigation
import CorePresenter
import CoreUILogic
import FeatureDetailsImpl
import FeatureLibraryImpl
import FeatureMainApi
import FeatureMainImpl
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// Narrower than this, the list is above the title's page instead of beside it.
private let wideFrom = 70
/// A title's page is asked for when the selection has rested this long on it, not for every row passed on the way.
private let restMillis = 250

/// Signed in: the titles on the left, the selected title's page on the right, the find box at the bottom. Typing always goes to the find box;
/// the arrows belong to the list.
@Composable
func BrowseScreen(_ parts: HourGlassParts, key: Main, navigator: any Navigator) {
    let kept = viewModel(BrowseKept.self) { BrowseKept(tab: BrowseTab(key.tab)) }
    let shell = remember { BrowseNavigator(kept: kept, outer: navigator) }
    let main = rememberPresenter { parts.main(Main(tab: BrowseTab(key.tab).mainTab)) }.present(navigator: shell)
    let tab = kept.tab.value
    // The shell hears which list shows, as from its own stack.
    LaunchedEffect(tab) { _ in main.eventSink(.tabShown(tab.mainTab)) }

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
                    BrowseList(parts, tab: tab, kept: kept, navigator: shell, onOtherTab: { main.eventSink(.tabSelected(tab.other.mainTab)) })
                }
            }
        } else {
            Box(Modifier.weight(1))
        }
        StatusLine(parts.notices, keys: "↑↓ title · tab \(tab.other.label) · enter play · ^F favourite · ^W watched · ^D ^U page · ^L accounts · ^O sign out")
    }
    Shortcut(.control("o"), "sign out") { main.eventSink(.signOutClicked) }
    Shortcut(.control("l"), "accounts") { main.eventSink(.switchAccountClicked) }
    QuitsOnSecondEscape(parts.notices)
}

/// The play key of the title beside the list, for the find box to press: Enter is typed there.
final class TitleKeys {
    var play: () -> Void = {}
}

/// One list (Movies or Shows) with its find box, and the selected title's page.
@Composable
private func BrowseList(_ parts: HourGlassParts, tab: BrowseTab, kept: BrowseKept, navigator: any Navigator, onOtherTab: @escaping () -> Void) {
    let terminal = LocalTerminal.current
    let screen = rememberPresenter { parts.library(tab.type) }.present(navigator: navigator)
    let state = screen.state
    let cards: [ShelfCard] = if case .loaded(let cards, _) = state.stage { cards } else { [] }
    let list = rememberListState()
    let selected = cards.isEmpty ? nil : cards[min(list.selected, cards.count - 1)]
    let rested = remember { mutableStateOf(String?.none) }
    let scroll = remember(selected?.id) { ScrollState() }
    let titleKeys = remember { TitleKeys() }

    // Another list (other words in the find box): the first row, or the title a presenter asked for.
    LaunchedEffect(cards.map(\.id)) { _ in
        list.selected = kept.wanted.value.flatMap { id in cards.firstIndex { $0.id == id } } ?? 0
        kept.wanted.value = nil
    }
    LaunchedEffect(kept.wanted.value) { _ in
        guard let id = kept.wanted.value else { return }
        if let index = cards.firstIndex(where: { $0.id == id }) { list.selected = index }
        kept.wanted.value = nil
    }
    LaunchedEffect(selected?.id) { _ in
        guard let id = selected?.id else { return }
        if rested.value != nil { try? await delay(restMillis) }
        if !Task.isCancelled { rested.value = id }
    }

    let keys: (KeyEvent) -> Bool = { event in
        if list.handle(event.key, count: cards.count) { return true }
        switch event.key {
        case .tab, .backTab: onOtherTab()
        case .control("d"): scroll.handle(.pageDown)
        case .control("u"): scroll.handle(.pageUp)
        case .control("r"): screen.eventSink(.retryClicked)
        case .escape:
            // Escape empties the find box first; with nothing in it, it is the screen's Back.
            guard !state.find.isEmpty else { return false }
            screen.eventSink(.findChanged(""))
        default: return false
        }
        return true
    }
    let listPanel: (Modifier) -> Void = { modifier in TitleList(state, cards, list, title: tab.label, modifier: modifier) }
    let titlePanel: (Modifier) -> Void = { modifier in
        if let card = selected {
            if rested.value == card.id {
                key(card.id) {
                    CompositionLocalProvider(LocalViewModelStoreOwner.provides(kept.title(card.id))) {
                        TitlePanel(parts, card: card, scroll: scroll, keys: titleKeys, navigator: navigator, modifier: modifier)
                    }
                }
            } else {
                Panel(card.title, modifier: modifier) { CardSummary(card) }
            }
        } else {
            Panel("Title", modifier: modifier) { Text("Nothing selected.", style: .dim) }
        }
    }

    if terminal.columns >= wideFrom {
        Row(Modifier.weight(1).fillMaxWidth()) {
            listPanel(Modifier.weight(2).fillMaxHeight())
            titlePanel(Modifier.weight(3).fillMaxHeight())
        }
    } else {
        listPanel(Modifier.fillMaxWidth().height(min(10, max(5, terminal.rows / 3))))
        titlePanel(Modifier.weight(1).fillMaxWidth())
    }
    Panel("Find", modifier: Modifier.fillMaxWidth()) {
        TextField(state.find, onValueChange: { screen.eventSink(.findChanged($0)) }, modifier: Modifier.focusedWhenShown().fillMaxWidth(),
                  placeholder: "type to find a title", onPreviewKey: keys, onSubmit: { titleKeys.play() })
    }
}

/// The left panel: the titles, one selected, a tick before one that was watched.
@Composable
private func TitleList(_ state: LibraryState, _ cards: [ShelfCard], _ list: ListState, title: String, modifier: Modifier) {
    Panel(cards.isEmpty ? title : "\(title) · \(cards.count)", modifier: modifier) {
        switch state.stage {
        case .loading(let message):
            Row(spacing: 1) {
                Spinner()
                Text("Loading \(message.destination)…", maxLines: 1)
            }
        case .failed(let reason):
            Column {
                Text(reason, color: .red)
                Text("^R tries again", style: .dim)
            }
        case .loaded:
            if cards.isEmpty {
                Text(state.find.isEmpty ? "Nothing here yet." : "Nothing matches “\(state.find)”.", style: .dim)
            } else {
                SelectableList(cards, id: \.id, state: list, modifier: Modifier.fillMaxSize()) { card, isSelected in
                    Row(spacing: 1) {
                        Text(card.watched ? "✓" : card.progress != nil ? "◐" : " ", color: .green)
                        Text(card.title + (card.subtitle.map { " (\($0))" } ?? ""), style: isSelected ? .bold : [], maxLines: 1)
                    }
                }
            }
        }
    }
}
