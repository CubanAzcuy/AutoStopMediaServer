import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// How long a notice stays.
private let noticeMillis = 3000

/// The bottom line of a screen: the notice while there is one, else the keys.
@Composable
public func StatusLine(keys: String, modifier: Modifier = .empty) {
    let notices = LocalNotices.current
    let notice = notices.text
    LaunchedEffect(notices.number) { _ in
        try? await delay(noticeMillis)
        if !Task.isCancelled { notices.clear() }
    }
    if notice.isEmpty {
        Text(keys, modifier: modifier, style: .dim, maxLines: 1)
    } else {
        Text(notice, modifier: modifier, color: .yellow, maxLines: 1)
    }
}
