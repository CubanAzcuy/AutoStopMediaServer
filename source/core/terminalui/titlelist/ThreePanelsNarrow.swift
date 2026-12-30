import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The list's height in a narrow window: a third of the window, between these.
private let fewestListRows = 5
private let mostListRows = 10

/// A narrow window: the list above the page. `rows`: the window's height.
@Composable
func ThreePanelsNarrow(rows: Int, left: @escaping (Modifier) -> Void, right: @escaping (Modifier) -> Void) {
    left(Modifier.fillMaxWidth().height(min(mostListRows, max(fewestListRows, rows / 3))))
    right(Modifier.weight(1).fillMaxWidth())
}
