import CoreUILogic
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The left panel: the titles, one selected, a tick before one that was watched.
@Composable
func TitleRowsPanel(_ rows: ListRows, _ list: ListState, modifier: Modifier = .empty) {
    Panel(
        rows.cards.isEmpty ? rows.title : "\(rows.title) · \(rows.cards.count)",
        modifier: modifier,
    ) {
        Column(Modifier.fillMaxSize()) {
            for (index, note) in rows.notes.enumerated() {
                key(index) { Text(note, style: .dim) }
            }
            if let waiting = rows.waiting {
                WaitingLine(waiting, maxLines: 1)
            } else if let failure = rows.failure {
                Text(failure, color: .red)
                if let hint = rows.failureHint { Text(hint, style: .dim) }
            } else if rows.cards.isEmpty {
                Text(rows.nothing, style: .dim)
            } else {
                SelectableList(
                    rows.cards,
                    id: \.id,
                    state: list,
                    modifier: Modifier.weight(1).fillMaxWidth(),
                ) { card, isSelected in
                    Row(spacing: 1) {
                        Text(card.watched ? "✓" : card.progress != nil ? "◐" : " ", color: .green)
                        Text(
                            card.title + (card.subtitle.map { " (\($0))" } ?? ""),
                            style: isSelected ? .bold : [],
                            maxLines: 1,
                        )
                    }
                }
            }
        }
    }
}
