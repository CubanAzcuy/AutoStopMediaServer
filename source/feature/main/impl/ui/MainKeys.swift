import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

extension Modifier {
    /// The keys of the whole screen: says when a keyboard is in use (`keysUsed`), offers letters to
    /// the list in front, and hears Escape.
    __consuming func mainKeys(
        keysUsed: MutableState<Bool>,
        listKeys: ListKeys,
        onTop: Bool,
        onEscape: @escaping () -> Void,
    ) -> Modifier {
        onPreviewKeyEvent { event in
            noteKeys(event, in: keysUsed)
            return heard(event, by: listKeys)
        }
        // A keyboard's Escape: left to the focus it only steps out of the group that has it, and is
        // used up.
        .onKeyEvent { event in
            guard onTop, event.key == Key.Escape else { return false }
            if event.type == .keyDown { onEscape() }
            return true
        }
        .noteTouches(keysUsed)
    }
}

/// Down, unused by the top bar, goes into the content.
func down(_ event: KeyEvent, to content: FocusRequester) -> Bool {
    event.type == .keyDown && event.key == Key.DirectionDown && content.requestFocus()
}

/// A keyboard's key, not the Back key itself (a phone's or a tablet's Back button sends that), says
/// keys are in use.
private func noteKeys(_ event: KeyEvent, in keysUsed: MutableState<Bool>) {
    if event.type == .keyDown && event.key != Key.Back && !keysUsed.value { keysUsed.value = true }
}

extension Modifier {
    /// A touch or a click says they aren't any more. It only looks: it takes nothing from what is
    /// under it.
    fileprivate __consuming func noteTouches(_ keysUsed: MutableState<Bool>) -> Modifier {
        pointerInput(true) { scope in
            try await scope.awaitPointerEventScope { events in
                while true {
                    let event = try await events.awaitPointerEvent(.initial)
                    if event.changes.contains(where: \.pressed) && keysUsed.value {
                        keysUsed.value = false
                    }
                }
            }
        }
    }
}

/// A key press on its way in: offered to the list in front.
private func heard(_ event: KeyEvent, by listKeys: ListKeys) -> Bool {
    // With Ctrl held, Android names no character: F is known by its key.
    guard event.type == .keyDown,
        let character = event.characters.first ?? (event.key == Key.F ? "f" : nil)
    else { return false }
    return listKeys.pressed(
        character,
        command: event.isCtrlPressed || event.isMetaPressed,
        otherModifier: event.isAltPressed,
    )
}
