import CoreNavigation
import CorePresenter
import CoreUILogic
import FeatureDetailsImpl
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// How many of a shelf's rows are listed before "and N more"; of the people, fewer.
private let rowsShown = 40
private let peopleShown = 8

/// "42% watched", with a bar.
func progressLine(_ part: Double) -> String {
    let percent = Int((min(max(part, 0), 1) * 100).rounded())
    let filled = percent / 10
    return String(repeating: "▓", count: filled) + String(repeating: "░", count: 10 - filled) + " \(percent)% watched"
}

/// What the list already knows of a title, while its page is not asked for yet.
@Composable
func CardSummary(_ card: ShelfCard) {
    Column(Modifier.fillMaxSize().padding(horizontal: 1), spacing: 1) {
        // The facts start with the year, which is all the subtitle says.
        if let facts = card.facts ?? card.subtitle { Text(facts, color: .cyan) }
        CardStatus(card)
        if let overview = card.overview { Text(overview) }
    }
}

@Composable
private func CardStatus(_ card: ShelfCard) {
    if card.watched {
        Text("✓ Watched", color: .green)
    } else if let progress = card.progress {
        Text(progressLine(progress), color: .green)
    }
}

/// The right panel: a title's page as its presenter has it. Taller than the panel, it scrolls.
@Composable
func TitlePanel(_ parts: HourGlassParts, card: ShelfCard, scroll: ScrollState, keys: TitleKeys?, navigator: any Navigator, modifier: Modifier) {
    let screen = rememberPresenter { parts.details(DetailsArguments(itemId: card.id, links: BrowserLinks(opener: parts.links))) }
        .present(navigator: navigator)
    let state = screen.state
    let send = screen.eventSink
    let isLoaded = state.itemInfo != nil
    let hasEpisodes = state.shelves.contains { $0.shelf == .episodes }
    SideEffect {
        keys?.play = { if isLoaded { send(.buttonClicked(.play)) } }
        keys?.hasEpisodes = hasEpisodes
    }

    Panel(state.itemInfo?.title ?? card.title, modifier: modifier) {
        Column(Modifier.fillMaxSize().padding(horizontal: 1).verticalScroll(scroll), spacing: 1) {
            // The title is the panel's.
            if let info = state.itemInfo {
                if !info.facts.isEmpty || !ageOf(info.badges).isEmpty {
                    Text(([ageOf(info.badges), info.facts].filter { !$0.isEmpty }).joined(separator: " · "), color: .cyan)
                }
                CardStatus(card)
                if let tagline = info.tagline, !tagline.isEmpty { Text(tagline, style: .dim) }
                if let overview = info.overview, !overview.isEmpty { Text(overview) }
                Buttons(state.actions, opensEpisodes: hasEpisodes && keys != nil, otherPicture: parts.playing.otherPictureLabel)
                // Chapters are left out: a long list of times that nothing here goes to.
                for row in state.shelves where row.shelf != .chapters {
                    key(row.shelf) { Shelf(row) }
                }
            } else if let error = state.error {
                Text(error, color: .red)
                Text("^T tries again", style: .dim)
            } else {
                // The facts start with the year, which is all the subtitle says.
                if let facts = card.facts ?? card.subtitle { Text(facts, color: .cyan) }
                Row(spacing: 1) {
                    Spinner()
                    Text("Loading…", style: .dim)
                }
            }
        }
    }
    let offersRestart = state.actions.buttons.contains { $0.action == .restart }
    Shortcut(.control("b"), "from the beginning", enabled: offersRestart) { send(.buttonClicked(.restart)) }
    Shortcut(.control("f"), "favourite", enabled: isLoaded) { send(.buttonClicked(.favorite)) }
    Shortcut(.control("w"), "watched", enabled: isLoaded) { send(.buttonClicked(.watched)) }
    Shortcut(.control("t"), "try again", enabled: state.error != nil) { send(.retryClicked) }
}

private func ageOf(_ badges: [MediaBadge]) -> String {
    for badge in badges {
        if case .ageRating(let rating) = badge { return rating }
    }
    return ""
}

/// The buttons of the page that the terminal has keys for, with what each would do now.
@Composable
private func Buttons(_ actions: DetailsActions, opensEpisodes: Bool, otherPicture: String) {
    Column {
        if opensEpisodes { Text("enter  Episodes") }
        for button in actions.buttons {
            key(button.action) {
                switch button.action {
                case .play:
                    Text((opensEpisodes ? "^P     " : "enter  ") + button.label)
                    Text("^T     \(otherPicture)")
                case .watched: Text("^W     \(button.label)" + (button.on ? " ✓" : ""))
                case .favorite: Text("^F     \(button.label)" + (button.on ? " ★" : ""))
                case .restart: Text("^B     \(button.label)")
                case .trailer, .mediaInfo: Box()
                }
            }
        }
    }
    if let notice = actions.notice { Text(notice, color: .yellow) }
}

private func titleOf(_ shelf: DetailsShelf) -> String {
    switch shelf {
    case .episodes: "Episodes"
    case .castAndCrew: "Cast and crew"
    case .chapters: "Chapters"
    case .extras: "Extras"
    case .moreLikeThis: "More like this"
    }
}

/// One shelf as lines of text: a show's episodes, the people, what is like it.
@Composable
private func Shelf(_ row: DetailsShelfRow) {
    let lines: [String] = switch row.content {
    case .stills(let stills): stills.map { [$0.subtitle, $0.title].compactMap { $0 }.joined(separator: " · ") }
    case .people(let people): people.map { $0.name + ($0.role.map { " — \($0)" } ?? "") }
    case .titles(let titles): titles.map { $0.title + ($0.subtitle.map { " (\($0))" } ?? "") }
    }
    let shown = row.shelf == .castAndCrew ? peopleShown : rowsShown
    Column {
        Text("\(titleOf(row.shelf)) · \(lines.count)", style: .bold)
        for (index, line) in lines.prefix(shown).enumerated() {
            key(index) { Text(line, maxLines: 1) }
        }
        if lines.count > shown { Text("and \(lines.count - shown) more", style: .dim) }
    }
}
