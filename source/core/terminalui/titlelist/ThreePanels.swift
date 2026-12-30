import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// Narrower than this, the list is above the title's page instead of beside it.
private let wideFrom = 70

/// A list, the page of what is selected in it, and the box under both. The terminal's two forms are a wide and a narrow window: this is
/// the one place that chooses between them for these panels.
@Composable
public func ThreePanels(left: @escaping (Modifier) -> Void, right: @escaping (Modifier) -> Void, bottom: @escaping () -> Void) {
    let terminal = LocalTerminal.current
    if terminal.columns >= wideFrom {
        ThreePanelsWide(left: left, right: right)
    } else {
        ThreePanelsNarrow(rows: terminal.rows, left: left, right: right)
    }
    bottom()
}
