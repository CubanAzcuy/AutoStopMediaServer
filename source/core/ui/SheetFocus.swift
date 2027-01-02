import SwiftMultiplatform
import SwiftMultiplatformRuntime

// Focus goes back to the control a sheet was opened from. The framework's own way back only knows
// where focus was when a key arrived behind the sheet's window, and a sheet that asks for focus
// itself leaves it nothing.

/// The control that has focus, of those a sheet can be opened from; and the sheets open over it.
private final class SheetFocus {
    var focused: FocusRequester?
    /// The target of a sheet that closed as another opened in its place.
    var handedOn: FocusRequester?
    var open = 0
}

nonisolated(unsafe) private let sheetFocus = SheetFocus()

private let returnFrames = 30
private let frameNanos: UInt64 = 16_000_000

/// A control a sheet can be opened from: put `modifier` before what makes it focusable.
@Composable
func sheetOpenerModifier() -> Modifier {
    let requester = remember { FocusRequester() }
    return Modifier.empty.focusRequester(requester)
        .onFocusChanged { state in
            if state.isFocused {
                sheetFocus.focused = requester
            } else if sheetFocus.focused === requester {
                sheetFocus.focused = nil
            }
        }
}

/// Part of a sheet: remembers what had focus as it opened, and gives it back once no sheet is left.
@Composable
func ReturnsFocusOnClose() {
    // Read in the first composition, before the sheet's own window asks for focus.
    let opener = remember { sheetFocus.focused ?? sheetFocus.handedOn }
    DisposableEffect(true) {
        sheetFocus.open += 1
        sheetFocus.handedOn = nil
        return {
            sheetFocus.open -= 1
            sheetFocus.handedOn = opener
            giveBack(opener)
        }
    }
}

private func giveBack(_ opener: FocusRequester?) {
    guard let opener else { return }
    Task { @MainActor in
        // The sheet's window has to be gone first.
        for _ in 0..<returnFrames {
            try? await Task.sleep(nanoseconds: frameNanos)
            // Another sheet took its place: that one gives it back.
            if sheetFocus.open > 0 { return }
            if opener.requestFocus() { break }
        }
        sheetFocus.handedOn = nil
    }
}
