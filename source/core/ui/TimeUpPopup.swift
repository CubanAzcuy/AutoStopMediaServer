import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A timed account's blocking "Time's up" over a page, while `message` (why) is set; nothing
/// otherwise. `onOk` ends the session.
@Composable
public func TimeUpPopup(_ message: String?, onOk: @escaping () -> Void) {
    if let message {
        NoticeSheet(title: "Time's up", message: message, onOk: onOk)
    }
}
