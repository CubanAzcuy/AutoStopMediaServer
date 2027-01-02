import CoreUILogic
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// A list of titles as three panels and the key line: its rows, the selected row's page, and its
/// box. Typing always goes to the box; the arrows belong to the list. A show that is opened takes
/// the list's place (`titles.show`). What it keeps is in the store it is composed in.
/// `opensEveryRow`: every row is a show, so Enter opens its episodes without asking its page.
/// `ownKeys`: the list's own keys, asked after the arrows; true when it took the key.
@Composable
public func TitleListPanels(
    _ rows: ListRows,
    find: FindBox,
    place: TitleListPlace,
    titles: TitleSlots,
    opensEveryRow: Bool,
    ownKeys: @escaping (KeyEvent) -> Bool,
) {
    // swiftlint:disable:next compose_view_model_injection - where the view model is got
    let kept = viewModel(TitleListKept.self) { TitleListKept() }
    let cards = rows.cards
    let list = kept.rows.list
    let selected = cards.isEmpty ? nil : cards[min(list.selected, cards.count - 1)]
    let scroll = remember(selected?.id) { ScrollState() }
    // The selected title's own: what the one before could do says nothing about this one.
    let pageKeys = remember(selected?.id) { TitlePageKeys() }
    KeepsSelection(
        kept.rows,
        ids: cards.map(\.id),
        isWaiting: rows.waiting != nil,
        wanted: place.wanted.value,
        onWantedTaken: { place.wanted.value = nil },
    )

    if let show = kept.openShow.value {
        key(show.id) {
            CompositionLocalProvider(LocalViewModelStoreOwner.provides(kept.showStore)) {
                titles.show(show, kept, { kept.closeShow() })
            }
        }
        return
    }

    let open: () -> Bool = {
        guard let selected, opensEveryRow || pageKeys.hasEpisodes else { return false }
        kept.openShow.value = selected
        return true
    }
    let keys: (KeyEvent) -> Bool = { event in
        if list.handle(event.key, count: cards.count) { return true }
        if ownKeys(event) { return true }
        switch event.key {
            case .tab: place.toNextTab()
            case .backTab: place.toPreviousTab()
            case .control("d"): scroll.handle(.pageDown)
            case .control("u"): scroll.handle(.pageUp)
            // The page's own Play: for a show, the episode its presenter picks.
            case .control("p"): pageKeys.play()
            // The same Play with the video shown the other way, which is then the way Enter plays.
            case .control("t"):
                titles.useOtherPicture()
                pageKeys.play()
            // Into a show, when there is nothing in the box for the arrow to move in.
            case .right: return find.text.isEmpty && open()
            // Escape empties the box first; with nothing in it, it is the screen's Back.
            case .escape:
                guard !find.text.isEmpty else { return false }
                find.onChange("")
            default: return false
        }
        return true
    }

    ThreePanels(
        left: { modifier in TitleRowsPanel(rows, list, modifier: modifier) },
        right: { modifier in
            RestedTitlePage(selected, kept: kept, modifier: modifier) { card in
                titles.page(card, pageKeys, scroll, modifier)
            }
        },
        bottom: {
            Panel(find.title, modifier: Modifier.fillMaxWidth()) {
                TextField(
                    find.text,
                    onValueChange: find.onChange,
                    modifier: Modifier.focusedWhenShown().fillMaxWidth(),
                    placeholder: find.placeholder,
                    onPreviewKey: keys,
                    onSubmit: { if !find.onEnter() && !open() { pageKeys.play() } },
                )
            }
        },
    )
    StatusLine(keys: place.keyLine)
}
