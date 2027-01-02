import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// A box over the screen with something to read and one answer.
@Composable
public func NoticeDialog(_ title: String, _ words: String, onOk: @escaping () -> Void) {
    // Every key is this box's while it shows; Enter, Space and Escape are its OK.
    let keys: (KeyEvent) -> Bool = { event in
        if event.key == .enter || event.key == .escape || event.key == .character(" ") { onOk() }
        return true
    }
    Dialog(title) {
        Column(spacing: 1) {
            Text(words)
            Text(
                "enter  OK",
                modifier: Modifier.focusedWhenShown().focusable().onKeyEvent(keys),
                style: .dim,
            )
        }
    }
}
