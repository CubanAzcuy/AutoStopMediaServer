import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// A wide window: the list beside the page.
@Composable
func ThreePanelsWide(left: @escaping (Modifier) -> Void, right: @escaping (Modifier) -> Void) {
    Row(Modifier.weight(1).fillMaxWidth()) {
        left(Modifier.weight(2).fillMaxHeight())
        right(Modifier.weight(3).fillMaxHeight())
    }
}
