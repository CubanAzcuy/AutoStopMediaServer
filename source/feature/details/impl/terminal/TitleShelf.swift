import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// How many of a shelf's rows are listed before "and N more"; of the people, fewer.
private let rowsShown = 40
private let peopleShown = 8

/// One shelf as lines of text: a show's episodes, the people, what is like it.
@Composable
func TitleShelf(_ row: DetailsShelfRow) {
    let lines: [String] =
        switch row.content {
            case .stills(let stills):
                stills.map { [$0.subtitle, $0.title].compactMap { $0 }.joined(separator: " · ") }
            case .people(let people): people.map { $0.name + ($0.role.map { " — \($0)" } ?? "") }
            case .titles(let titles):
                titles.map { $0.title + ($0.subtitle.map { " (\($0))" } ?? "") }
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

private func titleOf(_ shelf: DetailsShelf) -> String {
    switch shelf {
        case .episodes: "Episodes"
        case .castAndCrew: "Cast and crew"
        case .chapters: "Chapters"
        case .extras: "Extras"
        case .moreLikeThis: "More like this"
    }
}
