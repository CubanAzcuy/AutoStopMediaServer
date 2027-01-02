import CoreTerminalUI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The left panel of an open show: its episodes, one selected. `nothing`: said when there is no
/// row.
@Composable
func EpisodesList(
    state: MovieDetailsState,
    title: String,
    rows: [EpisodeRow],
    nothing: String,
    list: ListState,
    modifier: Modifier = .empty,
) {
    Panel(title, modifier: modifier) {
        if state.itemInfo == nil, state.error == nil {
            WaitingLine("Loading the episodes…", maxLines: 1)
        } else if let error = state.error {
            Text(error, color: .red)
        } else if rows.isEmpty {
            Text(nothing, style: .dim)
        } else {
            SelectableList(rows, id: \.still.id, state: list, modifier: Modifier.fillMaxSize()) {
                row,
                isSelected in
                Row(spacing: 1) {
                    if let numbers = row.still.subtitle, !numbers.isEmpty {
                        Text(numbers, style: .dim, maxLines: 1)
                    }
                    Text(row.still.title, style: isSelected ? .bold : [], maxLines: 1)
                }
            }
        }
    }
}
