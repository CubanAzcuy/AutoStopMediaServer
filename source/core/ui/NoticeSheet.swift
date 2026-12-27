import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Something to read and accept: `title`, `message`, then one choice the width of the sheet, `okLabel` (focused with a remote). Back and a
/// tap outside are OK too.
@Composable
public func NoticeSheet(title: String, message: String, okLabel: String = "OK", onOk: @escaping () -> Void) {
    HourGlassSheet(onDismiss: onOk) {
        let ink = LocalGlassColors.current.onGlass
        let typography = LocalAppTypography.current
        let ok = remember { FocusRequester() }
        let remote = LocalInputStyle.current == .remote
        BasicText(title, style: typography.headlineSmall.copy(color: ink))
        BasicText(message, style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.85)))
        Spacer(Modifier.empty.height(4))
        HourGlassRow(onClick: onOk, modifier: Modifier.empty.fillMaxWidth().focusRequester(ok)) { rowInk in
            BasicText(okLabel, style: typography.labelLarge.copy(color: rowInk))
        }
        LaunchedEffect(remote) { _ in
            if remote { _ = await ok.requestWhenReady() }
        }
    }
}
