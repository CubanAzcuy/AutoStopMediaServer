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
    let episodeCard = selected.map {
        ShelfCard(id: $0.still.id, title: $0.still.title, subtitle: $0.still.subtitle)
    }

    ThreePanels(
        left: { modifier in
            EpisodesList(
                state: state,
                title: all.isEmpty ? show.title : "\(show.title) · \(rows.count)",
                rows: rows,
                nothing: state.episodesLoading
                    ? "Loading…"
                    : all.isEmpty ? "No episodes here." : "No episode matches “\(found.value)”.",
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
            Panel("Find in \(show.title)", modifier: Modifier.fillMaxWidth()) {
                TextField(
                    found.value,
                    onValueChange: { found.value = $0 },
                    modifier: Modifier.focusedWhenShown().fillMaxWidth(),
                    placeholder: "type to find an episode",
                    onPreviewKey: keys,
                    onSubmit: { if let selected { onEvent(.play(selected)) } },
                )
            }
        },
    )
    StatusLine(keys: episodesKeyLine)
}
