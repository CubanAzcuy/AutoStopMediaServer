import CoreNavigation
import CoreUILogic
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// Narrower than this, the list is above the title's page instead of beside it.
private let wideFrom = 70
/// A title's page is asked for when the selection has rested this long on it, not for every row passed on the way.
private let restMillis = 250

/// What the left panel lists, as a tab's presenter has it.
struct BrowseRows {
    var title: String
    var cards: [ShelfCard] = []
    /// Shown with a spinner instead of the list.
    var waiting: String?
    var failure: String?
    var failureHint: String?
    /// Said when there is no card.
    var nothing: String
    /// Lines above the list.
    var notes: [String] = []
}

/// The box at the bottom. `onEnter`: Enter's own meaning in this tab, true when it took the key; else Enter opens or plays the row.
struct FindBox {
    var text: String
    var placeholder: String
    var onChange: (String) -> Void
    var onEnter: () -> Bool = { false }
}

/// What the page beside the list tells the keys: how to play it, and whether it is a show with episodes to open. Enter is typed in the
/// find box, so the box has to know.
final class TitleKeys {
    var play: () -> Void = {}
    var hasEpisodes = false
}

/// The list above the page (narrow) or beside it, and the box under both.
@Composable
func ThreePanels(left: @escaping (Modifier) -> Void, right: @escaping (Modifier) -> Void, bottom: @escaping () -> Void) {
    let terminal = LocalTerminal.current
    if terminal.columns >= wideFrom {
        Row(Modifier.weight(1).fillMaxWidth()) {
            left(Modifier.weight(2).fillMaxHeight())
            right(Modifier.weight(3).fillMaxHeight())
        }
    } else {
        left(Modifier.fillMaxWidth().height(min(10, max(5, terminal.rows / 3))))
        right(Modifier.weight(1).fillMaxWidth())
    }
    bottom()
}

/// The page of `card` in the right panel: what the list knows at once, and its own page when the selection has rested on it.
@Composable
func RestedTitlePanel(_ parts: HourGlassParts, card: ShelfCard?, kept: BrowseKept, keys: TitleKeys?, scroll: ScrollState,
                      navigator: any Navigator, modifier: Modifier) {
    let rested = remember { mutableStateOf(String?.none) }
    LaunchedEffect(card?.id) { _ in
        guard let id = card?.id else { return }
        if rested.value != nil { try? await delay(restMillis) }
        if !Task.isCancelled { rested.value = id }
    }
    if let card {
        if rested.value == card.id {
            key(card.id) {
                CompositionLocalProvider(LocalViewModelStoreOwner.provides(kept.title(card.id))) {
                    TitlePanel(parts, card: card, scroll: scroll, keys: keys, navigator: navigator, modifier: modifier)
                }
            }
        } else {
            Panel(card.title, modifier: modifier) { CardSummary(card) }
        }
    } else {
        Panel("Title", modifier: modifier) { Text("Nothing selected.", style: .dim) }
    }
}

/// One tab's three panels: its rows, the selected row's page, and its box. A show that is opened takes the left panel (`ShowPanels`).
@Composable
func BrowsePanels(_ parts: HourGlassParts, tab: BrowseTab, kept: BrowseKept, rows: BrowseRows, find: FindBox, navigator: any Navigator,
                  toTab: @escaping (BrowseTab) -> Void, opensEveryRow: Bool, tabKeys: @escaping (KeyEvent) -> Bool) {
    let cards = rows.cards
    let keptRows = kept.rows(tab.rawValue)
    let list = keptRows.list
    let selected = cards.isEmpty ? nil : cards[min(list.selected, cards.count - 1)]
    let scroll = remember(selected?.id) { ScrollState() }
    // The selected title's own: what the one before could do says nothing about this one.
    let titleKeys = remember(selected?.id) { TitleKeys() }
    let openShow = kept.openShow(tab)

    // Another list (other words in the box): the first row, or the title a presenter asked for.
    // The same list again (back from the player, or from a show) keeps its row.
    // Right after the frame, not a moment later: an arrow pressed at once must count from the new first row.
    let ids = cards.map(\.id)
    let isWaiting = rows.waiting != nil
    SideEffect {
        guard keptRows.ids != ids else { return }
        if keptRows.ids != nil || !ids.isEmpty {
            list.selected = kept.wanted.value.flatMap { id in ids.firstIndex(of: id) } ?? 0
            kept.wanted.value = nil
        }
        // While it loads there are no rows: that is not another list.
        if !ids.isEmpty || !isWaiting { keptRows.ids = ids }
    }
    LaunchedEffect(kept.wanted.value) { _ in
        guard let id = kept.wanted.value else { return }
        if let index = cards.firstIndex(where: { $0.id == id }) { list.selected = index }
        kept.wanted.value = nil
    }

    if let show = openShow.value {
        key(show.id) {
            CompositionLocalProvider(LocalViewModelStoreOwner.provides(kept.showStore(tab))) {
                ShowPanels(parts, show: show, kept: kept, rows: kept.rows(BrowseKept.episodes(tab)), navigator: navigator,
                           onLeave: { kept.closeShow(tab) })
            }
        }
        return
    }

    let open: () -> Bool = {
        guard let selected, opensEveryRow || titleKeys.hasEpisodes else { return false }
        openShow.value = selected
        return true
    }
    let keys: (KeyEvent) -> Bool = { event in
        if list.handle(event.key, count: cards.count) { return true }
        if tabKeys(event) { return true }
        switch event.key {
        case .tab: toTab(tab.next)
        case .backTab: toTab(tab.previous)
        case .control("d"): scroll.handle(.pageDown)
        case .control("u"): scroll.handle(.pageUp)
        // The page's own Play: for a show, the episode its presenter picks.
        case .control("p"): titleKeys.play()
        // The same Play with the video shown the other way, which is then the way Enter plays.
        case .control("t"):
            parts.playing.useOtherPicture()
            titleKeys.play()
        // Into a show, when there is nothing in the box for the arrow to move in.
        case .right: return find.text.isEmpty && open()
        case .escape:
            // Escape empties the box first; with nothing in it, it is the screen's Back.
            guard !find.text.isEmpty else { return false }
            find.onChange("")
        default: return false
        }
        return true
    }

    ThreePanels(
        left: { modifier in TitleRows(rows, list, modifier: modifier) },
        right: { modifier in
            RestedTitlePanel(parts, card: selected, kept: kept, keys: titleKeys, scroll: scroll, navigator: navigator, modifier: modifier)
        },
        bottom: {
            Panel(tab == .search ? "Search" : "Find", modifier: Modifier.fillMaxWidth()) {
                TextField(find.text, onValueChange: find.onChange, modifier: Modifier.focusedWhenShown().fillMaxWidth(), placeholder: find.placeholder,
                          onPreviewKey: keys, onSubmit: { if !find.onEnter() && !open() { titleKeys.play() } })
            }
        })
}

/// The left panel: the titles, one selected, a tick before one that was watched.
@Composable
private func TitleRows(_ rows: BrowseRows, _ list: ListState, modifier: Modifier) {
    Panel(rows.cards.isEmpty ? rows.title : "\(rows.title) · \(rows.cards.count)", modifier: modifier) {
        Column(Modifier.fillMaxSize()) {
            for (index, note) in rows.notes.enumerated() {
                key(index) { Text(note, style: .dim) }
            }
            if let waiting = rows.waiting {
                Row(spacing: 1) {
                    Spinner()
                    Text(waiting, maxLines: 1)
                }
            } else if let failure = rows.failure {
                Text(failure, color: .red)
                if let hint = rows.failureHint { Text(hint, style: .dim) }
            } else if rows.cards.isEmpty {
                Text(rows.nothing, style: .dim)
            } else {
                SelectableList(rows.cards, id: \.id, state: list, modifier: Modifier.weight(1).fillMaxWidth()) { card, isSelected in
                    Row(spacing: 1) {
                        Text(card.watched ? "✓" : card.progress != nil ? "◐" : " ", color: .green)
                        Text(card.title + (card.subtitle.map { " (\($0))" } ?? ""), style: isSelected ? .bold : [], maxLines: 1)
                    }
                }
            }
        }
    }
}
