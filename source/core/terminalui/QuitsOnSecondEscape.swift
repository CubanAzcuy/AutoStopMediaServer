import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

public let pressAgainToQuit = "Press Esc again to quit."

/// Escape on the first screen: once says how to quit, twice quits. A screen's own Back, written
/// after this, is asked first.
@Composable
public func QuitsOnSecondEscape() {
    let terminal = LocalTerminal.current
    let notices = LocalNotices.current
    let armed = remember { mutableStateOf(0) }
    BackHandler {
        if armed.value != 0, armed.value == notices.number, notices.text == pressAgainToQuit {
            terminal.exit(0)
        } else {
            notices.show(pressAgainToQuit)
            armed.value = notices.number
        }
    }
}
