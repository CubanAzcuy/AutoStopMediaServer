import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The list's height: a third of the window, between these.
private let fewestListRows = 5
private let mostListRows = 10

/// A list, the page of what is selected in it, and the box under both, in a narrow window: the list
/// above the page.
@Composable
public func ThreePanelsNarrow(
    modifier: Modifier = .empty,
    left: @escaping (Modifier) -> Void,
    right: @escaping (Modifier) -> Void,
    bottom: @escaping () -> Void,
) {
    let rows = LocalTerminal.current.rows
    // It takes the room the caller's other lines leave.
    Column(modifier.weight(1).fillMaxWidth()) {
        left(Modifier.fillMaxWidth().height(min(mostListRows, max(fewestListRows, rows / 3))))
        right(Modifier.weight(1).fillMaxWidth())
        bottom()
    }
}
