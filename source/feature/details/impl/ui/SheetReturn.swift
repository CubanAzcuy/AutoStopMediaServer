import SwiftMultiplatform
import SwiftMultiplatformRuntime

// Focus goes back to what opened a sheet, as a dialog's close does in Kotlin: the framework's own
// way back loses it on this page.

/// Where the open sheet was opened from: the focus requester of a button, the description, or a row
/// of them.
final class SheetOpener {
    var requester: FocusRequester?

    /// Remembers `requester` (on a row, which of its children has focus) before its sheet opens.
    func opening(_ requester: FocusRequester) {
        requester.saveFocusedChild()
        self.requester = requester
    }
}

private let returnFrames = 30

/// Once no sheet is open (`open` false again), focus returns to what `opener` remembers. A row
/// gives it to the child that had it.
@Composable
func ReturnsFocus(_ opener: SheetOpener, open: Bool) {
    LaunchedEffect(open) { _ in
        guard !open, let requester = opener.requester else { return }
        // The sheet's window has to be gone first.
        for _ in 0..<returnFrames {
            _ = try? await withFrameNanos { _ in }
            if Task.isCancelled { return }
            if requester.restoreFocusedChild() || requester.requestFocus() { break }
        }
        opener.requester = nil
    }
}
