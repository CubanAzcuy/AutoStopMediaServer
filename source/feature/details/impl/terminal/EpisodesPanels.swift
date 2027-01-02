import CoreTerminalUI
import CoreUILogic
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

private let episodesKeyLine =
    "esc back · ↑↓ episode · enter play · ^T other way · ^F favourite · ^W watched · ^D ^U page"

/// A show's episodes as three panels and the key line: the episodes on the left, the selected
/// episode's page on the right (`episodePage`), and a box that finds among the episodes. Escape or
/// Left goes back to the list.
@Composable
func EpisodesPanels(
    state: MovieDetailsState,
    show: ShelfCard,
    kept: TitleListKept,
    onEvent: @escaping (EpisodesEvent) -> Void,
    episodePage: @escaping (ShelfCard, ScrollState, Modifier) -> Void,
) {
    let keptRows = kept.episodes
    let found = keptRows.find
    let list = keptRows.list
    let all = episodesOf(state)
    let words = found.value.lowercased()
    let rows = episodes(all, matching: words)
    let selected = rows.isEmpty ? nil : rows[min(list.selected, rows.count - 1)]
    let scroll = remember(selected?.still.id) { ScrollState() }
    ResetsSelection(keptRows, words: words)

    let keys = episodeKeys(
        list,
        count: rows.count,
        selected: selected,
        scroll: scroll,
        found: found,
        onEvent: onEvent,
    )
    let episodeCard = selected.map(cardOf)
    ThreePanels(
        left: { modifier in
            ShowList(
                state,
                show: show.title,
                rows: rows,
                words: found.value,
                list: list,
                modifier: modifier,
            )
        },
        right: { modifier in
            RestedTitlePage(episodeCard, kept: kept, modifier: modifier) { card in
                episodePage(card, scroll, modifier)
            }
        },
        bottom: {
            FindEpisode(
                show.title,
                words: found.value,
                onWordsChange: { found.value = $0 },
                onKey: keys,
                onPlay: { if let selected { onEvent(.play(selected)) } },
            )
        },
    )
    StatusLine(keys: episodesKeyLine)
}

private func cardOf(_ row: EpisodeRow) -> ShelfCard {
    ShelfCard(id: row.still.id, title: row.still.title, subtitle: row.still.subtitle)
}

/// The list's keys first, then the screen's own.
private func episodeKeys(
    _ list: ListState,
    count: Int,
    selected: EpisodeRow?,
    scroll: ScrollState,
    found: MutableState<String>,
    onEvent: @escaping (EpisodesEvent) -> Void,
) -> (KeyEvent) -> Bool {
    { event in
        if list.handle(event.key, count: count) { return true }
        return episodeKey(
            event.key,
            selected: selected,
            scroll: scroll,
            found: found,
            onEvent: onEvent,
        )
    }
}

/// Other words: the first match. The same words again (back from the player) keep the row.
@Composable
private func ResetsSelection(_ kept: RowsKept, words: String) {
    SideEffect {
        if kept.ids != [words] { kept.list.selected = 0 }
        kept.ids = [words]
    }
}

/// The show's episodes that match `words`, or why there are none.
@Composable
private func ShowList(
    _ state: MovieDetailsState,
    show: String,
    rows: [EpisodeRow],
    words: String,
    list: ListState,
    modifier: Modifier = .empty,
) {
    let all = episodesOf(state)
    EpisodesList(
        state: state,
        title: all.isEmpty ? show : "\(show) · \(rows.count)",
        rows: rows,
        nothing: state.episodesLoading
            ? "Loading…"
            : all.isEmpty ? "No episodes here." : "No episode matches “\(words)”.",
        list: list,
        modifier: modifier,
    )
}

/// A key the list did not take. False: it is not used here.
private func episodeKey(
    _ key: Key,
    selected: EpisodeRow?,
    scroll: ScrollState,
    found: MutableState<String>,
    onEvent: (EpisodesEvent) -> Void,
) -> Bool {
    switch key {
        case .control("d"): scroll.handle(.pageDown)
        case .control("u"): scroll.handle(.pageUp)
        case .control("t"): if let selected { onEvent(.playTheOtherWay(selected)) }
        case .left:
            guard found.value.isEmpty else { return false }
            onEvent(.leave)
        // Never the screen's Back from here: Escape empties the box, then leaves the show.
        case .escape: if found.value.isEmpty { onEvent(.leave) } else { found.value = "" }
        // The tabs are the list's.
        case .tab, .backTab: break
        default: return false
    }
    return true
}

/// The box that finds among the show's episodes.
@Composable
private func FindEpisode(
    _ show: String,
    words: String,
    onWordsChange: @escaping (String) -> Void,
    onKey: @escaping (KeyEvent) -> Bool,
    onPlay: @escaping () -> Void,
) {
    Panel("Find in \(show)", modifier: Modifier.fillMaxWidth()) {
        TextField(
            words,
            onValueChange: onWordsChange,
            modifier: Modifier.focusedWhenShown().fillMaxWidth(),
            placeholder: "type to find an episode",
            onPreviewKey: onKey,
            onSubmit: onPlay,
        )
    }
}
