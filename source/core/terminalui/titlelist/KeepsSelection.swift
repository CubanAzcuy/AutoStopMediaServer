import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// Keeps the selected row right as the list changes. Another list (other words in the box): the
/// first row, or the title a presenter asked for (`wanted`). The same list again (back from the
/// player, or from a show) keeps its row.
@Composable
func KeepsSelection(
    _ kept: RowsKept,
    ids: [String],
    isWaiting: Bool,
    wanted: String?,
    onWantedTaken: @escaping () -> Void,
) {
    let list = kept.list
    // Right after the frame, not a moment later: an arrow pressed at once must count from the new
    // first row.
    SideEffect {
        guard kept.ids != ids else { return }
        if kept.ids != nil || !ids.isEmpty {
            list.selected = wanted.flatMap { id in ids.firstIndex(of: id) } ?? 0
            onWantedTaken()
        }
        // While it loads there are no rows: that is not another list.
        if !ids.isEmpty || !isWaiting { kept.ids = ids }
    }
    LaunchedEffect(wanted) { _ in
        guard let id = wanted else { return }
        if let index = ids.firstIndex(of: id) { list.selected = index }
        onWantedTaken()
    }
}
