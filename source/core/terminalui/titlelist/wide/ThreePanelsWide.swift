import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// A list, the page of what is selected in it, and the box under both, in a wide window: the list
/// beside the page. `ThreePanels` is this or the narrow one, as the window is.
@Composable
public func ThreePanelsWide(
    modifier: Modifier = .empty,
    left: @escaping (Modifier) -> Void,
    right: @escaping (Modifier) -> Void,
    bottom: @escaping () -> Void,
) {
    // It takes the room the caller's other lines leave.
    Column(modifier.weight(1).fillMaxWidth()) {
        Row(Modifier.weight(1).fillMaxWidth()) {
            left(Modifier.weight(2).fillMaxHeight())
            right(Modifier.weight(3).fillMaxHeight())
        }
        bottom()
    }
}
