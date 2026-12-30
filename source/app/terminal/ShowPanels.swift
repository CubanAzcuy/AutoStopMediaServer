import CoreNavigation
import CorePresenter
import CoreUILogic
import FeatureDetailsImpl
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// One episode as the show's page lists it, with its place in that list: the presenter is told the place when it is played.
private struct EpisodeRow: Hashable {
    var place: Int
    var still: StillCardItem
}

/// A show opened from a list: its episodes take the left panel, the selected episode's page is on the right, and the box finds among
/// the episodes. The episodes and playing one are the show's own page's (`MovieDetailsPresenter`, kept in the store the caller provides);
/// Escape or Left goes back to the list.
@Composable
func ShowPanels(_ parts: HourGlassParts, show: ShelfCard, kept: BrowseKept, rows keptRows: RowsKept, navigator: any Navigator,
                onLeave: @escaping () -> Void) {
    let found = keptRows.find
    let list = keptRows.list
    let page = rememberPresenter { parts.details(DetailsArguments(itemId: show.id, links: BrowserLinks(opener: parts.links))) }
        .present(navigator: navigator)
    let state = page.state
    let all = episodesOf(state)
    let words = found.value.lowercased()
    let rows = words.isEmpty ? all : all.filter { ($0.still.title + " " + ($0.still.subtitle ?? "")).lowercased().contains(words) }
    let selected = rows.isEmpty ? nil : rows[min(list.selected, rows.count - 1)]
    let scroll = remember(selected?.still.id) { ScrollState() }
    // Other words: the first match. The same words again (back from the player) keep the row.
    SideEffect {
        if keptRows.ids != [words] { list.selected = 0 }
        keptRows.ids = [words]
    }

    let keys: (KeyEvent) -> Bool = { event in
        if list.handle(event.key, count: rows.count) { return true }
        switch event.key {
        case .control("d"): scroll.handle(.pageDown)
        case .control("u"): scroll.handle(.pageUp)
        case .control("t"):
            guard let selected else { return true }
            parts.playing.useOtherPicture()
            page.eventSink(.cardClicked(.episodes, index: selected.place, id: selected.still.id))
        case .left:
            guard found.value.isEmpty else { return false }
            onLeave()
        // Never the screen's Back from here: Escape empties the box, then leaves the show.
        case .escape: if found.value.isEmpty { onLeave() } else { found.value = "" }
        // The tabs are the list's.
        case .tab, .backTab: break
        default: return false
        }
        return true
    }
    let episodeCard = selected.map { ShelfCard(id: $0.still.id, title: $0.still.title, subtitle: $0.still.subtitle) }

    ThreePanels(
        left: { modifier in
            Panel(all.isEmpty ? show.title : "\(show.title) · \(rows.count)", modifier: modifier) {
                if state.itemInfo == nil, state.error == nil {
                    Row(spacing: 1) {
                        Spinner()
                        Text("Loading the episodes…", maxLines: 1)
                    }
                } else if let error = state.error {
                    Text(error, color: .red)
                } else if rows.isEmpty {
                    Text(all.isEmpty ? "No episodes here." : "No episode matches “\(found.value)”.", style: .dim)
                } else {
                    SelectableList(rows, id: \.still.id, state: list, modifier: Modifier.fillMaxSize()) { row, isSelected in
                        Row(spacing: 1) {
                            if let numbers = row.still.subtitle, !numbers.isEmpty { Text(numbers, style: .dim, maxLines: 1) }
                            Text(row.still.title, style: isSelected ? .bold : [], maxLines: 1)
                        }
                    }
                }
            }
        },
        right: { modifier in
            RestedTitlePanel(parts, card: episodeCard, kept: kept, keys: nil, scroll: scroll, navigator: navigator, modifier: modifier)
        },
        bottom: {
            Panel("Find in \(show.title)", modifier: Modifier.fillMaxWidth()) {
                TextField(found.value, onValueChange: { found.value = $0 }, modifier: Modifier.focusedWhenShown().fillMaxWidth(),
                          placeholder: "type to find an episode", onPreviewKey: keys,
                          onSubmit: { if let selected { page.eventSink(.cardClicked(.episodes, index: selected.place, id: selected.still.id)) } })
            }
        })
    if let notice = state.actions.notice {
        LaunchedEffect(notice) { _ in parts.notices.show(notice) }
    }
}

private func episodesOf(_ state: MovieDetailsState) -> [EpisodeRow] {
    guard let row = state.shelves.first(where: { $0.shelf == .episodes }), case .stills(let stills) = row.content else { return [] }
    return stills.enumerated().map { EpisodeRow(place: $0.offset, still: $0.element) }
}
