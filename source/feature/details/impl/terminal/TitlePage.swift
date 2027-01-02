import CorePresenter
import CoreTerminalUI
import CoreUILogic
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The right panel: a title's page as its presenter has it. Taller than the panel, it scrolls.
@Composable
func TitlePage(
    _ state: MovieDetailsState,
    card: ShelfCard,
    otherPictureLabel: String,
    keys: TitlePageKeys?,
    scroll: ScrollState,
    onEvent: EventSink<MovieDetailsEvent>,
    modifier: Modifier = .empty,
) {
    let isLoaded = state.itemInfo != nil
    let hasEpisodes = state.shelves.contains { $0.shelf == .episodes }
    SideEffect {
        keys?.play = { if isLoaded { onEvent(.buttonClicked(.play)) } }
        keys?.hasEpisodes = hasEpisodes
    }

    Panel(state.itemInfo?.title ?? card.title, modifier: modifier) {
        Column(Modifier.fillMaxSize().padding(horizontal: 1).verticalScroll(scroll), spacing: 1) {
            // The title is the panel's.
            if let info = state.itemInfo {
                if !info.facts.isEmpty || !ageOf(info.badges).isEmpty {
                    Text(
                        ([ageOf(info.badges), info.facts].filter { !$0.isEmpty })
                            .joined(separator: " · "),
                        color: .cyan,
                    )
                }
                CardStatus(card)
                if let tagline = info.tagline, !tagline.isEmpty { Text(tagline, style: .dim) }
                if let overview = info.overview, !overview.isEmpty { Text(overview) }
                TitleButtons(
                    state.actions,
                    opensEpisodes: hasEpisodes && keys != nil,
                    otherPicture: otherPictureLabel,
                )
                // Chapters are left out: a long list of times that nothing here goes to.
                for row in state.shelves where row.shelf != .chapters {
                    key(row.shelf) { TitleShelf(row) }
                }
            } else if let error = state.error {
                Text(error, color: .red)
                Text("^T tries again", style: .dim)
            } else {
                // The facts start with the year, which is all the subtitle says.
                if let facts = card.facts ?? card.subtitle { Text(facts, color: .cyan) }
                WaitingLine("Loading…", style: .dim)
            }
        }
    }
    TitleShortcuts(state, onEvent: onEvent)
}

@Composable
private func TitleShortcuts(_ state: MovieDetailsState, onEvent: EventSink<MovieDetailsEvent>) {
    let isLoaded = state.itemInfo != nil
    let offersRestart = state.actions.buttons.contains { $0.action == .restart }
    Shortcut(.control("b"), "from the beginning", enabled: offersRestart) {
        onEvent(.buttonClicked(.restart))
    }
    Shortcut(.control("f"), "favourite", enabled: isLoaded) { onEvent(.buttonClicked(.favorite)) }
    Shortcut(.control("w"), "watched", enabled: isLoaded) { onEvent(.buttonClicked(.watched)) }
    Shortcut(.control("t"), "try again", enabled: state.error != nil) { onEvent(.retryClicked) }
}

/// The age rating among a title's badges; "" when it has none.
private func ageOf(_ badges: [MediaBadge]) -> String {
    for badge in badges {
        if case .ageRating(let rating) = badge { return rating }
    }
    return ""
}
