import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// Something is being waited for: a spinner and what for.
@Composable
public func WaitingLine(_ what: String, style: TextStyle = [], maxLines: Int = .max) {
    Row(spacing: 1) {
        Spinner()
        Text(what, style: style, maxLines: maxLines)
    }
}
