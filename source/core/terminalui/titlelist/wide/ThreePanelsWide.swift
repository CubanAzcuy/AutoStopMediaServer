import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// A list, the page of what is selected in it, and the box under both, in a wide window: the list
/// beside the page. `ThreePanels` is this or the narrow one, as the window is.
/// composelint:ignore ModifierMissing - a screen's whole layout
@Composable
public func ThreePanelsWide(
    left: @escaping (Modifier) -> Void,
    right: @escaping (Modifier) -> Void,
    bottom: @escaping () -> Void,
) {
    Row(Modifier.weight(1).fillMaxWidth()) {
        left(Modifier.weight(2).fillMaxHeight())
        right(Modifier.weight(3).fillMaxHeight())
    }
    bottom()
}
