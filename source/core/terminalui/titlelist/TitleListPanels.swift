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
    modifier: Modifier = .empty,
    ownKeys: @escaping (KeyEvent) -> Bool,
) {
    // swiftlint:disable:next compose_view_model_injection - the list's own kept state, no presenter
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

    Column(modifier.weight(1).fillMaxWidth()) {
        if let show = kept.openShow.value {
            OpenedShow(show, kept: kept, titles: titles)
        } else {
            let listKeys = TitleListKeys(
                list: list,
                count: cards.count,
                ownKeys: ownKeys,
                find: find,
                place: place,
                scroll: scroll,
                pageKeys: pageKeys,
                titles: titles,
                kept: kept,
                selected: selected,
                opensEveryRow: opensEveryRow,
            )
            ListPanels(rows, keys: listKeys)
            StatusLine(keys: place.keyLine)
        }
    }
}

/// The rows, the selected one's page and the box.
@Composable
private func ListPanels(_ rows: ListRows, keys: TitleListKeys) {
    let list = keys.list
    let selected = keys.selected
    let kept = keys.kept
    let find = keys.find
    let titles = keys.titles
    let pageKeys = keys.pageKeys
    let scroll = keys.scroll
    ThreePanels(
        left: { modifier in TitleRowsPanel(rows, list, modifier: modifier) },
        right: { modifier in
            RestedTitlePage(selected, kept: kept, modifier: modifier) { card in
                titles.page(card, pageKeys, scroll, modifier)
            }
        },
        bottom: {
            FindPanel(
                find,
                onKey: { keys.take($0) },
                onSubmit: { keys.submit() },
            )
        },
    )
}

/// The show's own panels, in the list's place.
@Composable
private func OpenedShow(_ show: ShelfCard, kept: TitleListKept, titles: TitleSlots) {
    key(show.id) {
        CompositionLocalProvider(LocalViewModelStoreOwner.provides(kept.showStore)) {
            titles.show(show, kept, { kept.closeShow() })
        }
    }
}

@Composable
private func FindPanel(
    _ find: FindBox,
    onKey: @escaping (KeyEvent) -> Bool,
    onSubmit: @escaping () -> Void,
) {
    Panel(find.title, modifier: Modifier.fillMaxWidth()) {
        TextField(
            find.text,
            onValueChange: find.onChange,
            modifier: Modifier.focusedWhenShown().fillMaxWidth(),
            placeholder: find.placeholder,
            onPreviewKey: onKey,
            onSubmit: onSubmit,
        )
    }
}

/// What the keys do in the list's box.
private struct TitleListKeys {
    let list: ListState
    let count: Int
    let ownKeys: (KeyEvent) -> Bool
    let find: FindBox
    let place: TitleListPlace
    let scroll: ScrollState
    let pageKeys: TitlePageKeys
    let titles: TitleSlots
    let kept: TitleListKept
    let selected: ShelfCard?
    let opensEveryRow: Bool

    /// Into the selected title, if it is a show. False: it is not.
    func open() -> Bool {
        guard let selected, opensEveryRow || pageKeys.hasEpisodes else { return false }
        kept.openShow.value = selected
        return true
    }

    /// Enter: the list's own meaning, else into a show, else Play.
    func submit() {
        if !find.onEnter() && !open() { pageKeys.play() }
    }

    /// Whether the key was used: by the rows, by the list's own keys, or here.
    func take(_ event: KeyEvent) -> Bool {
        if list.handle(event.key, count: count) { return true }
        if ownKeys(event) { return true }
        switch event.key {
            case .tab: place.toNextTab()
            case .backTab: place.toPreviousTab()
            case .control: return takesControl(event.key)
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

    /// The selected title's page: scrolling it, and its Play.
    private func takesControl(_ key: Key) -> Bool {
        switch key {
            case .control("d"): scroll.handle(.pageDown)
            case .control("u"): scroll.handle(.pageUp)
            // The page's own Play: for a show, the episode its presenter picks.
            case .control("p"): pageKeys.play()
            // The same Play with the video shown the other way, which is then the way Enter plays.
            case .control("t"):
                titles.useOtherPicture()
                pageKeys.play()
            default: return false
        }
        return true
    }
}
