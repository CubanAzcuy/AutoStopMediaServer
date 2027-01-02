import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Something to read and accept: `title`, `message`, then one choice the width of the sheet,
/// `okLabel` (focused for a remote or a keyboard). Back and a tap outside are OK too.
@Composable
public func NoticeSheet(
    title: String,
    message: String,
    okLabel: String = "OK",
    onOk: @escaping () -> Void,
) {
    PlatformAlert(
        title: title,
        message: message,
        cancel: PlatformChoice(okLabel, action: onOk),
        confirm: nil,
    ) {
        OwnNoticeSheet(title: title, message: message, okLabel: okLabel, onOk: onOk)
    }
}

@Composable
private func OwnNoticeSheet(
    title: String,
    message: String,
    okLabel: String,
    onOk: @escaping () -> Void,
) {
    HourGlassSheet(onDismiss: onOk) {
        let ink = LocalGlassColors.current.onGlass
        let typography = LocalAppTypography.current
        let ok = remember { FocusRequester() }
        BasicText(title, style: typography.headlineSmall.copy(color: ink))
        BasicText(message, style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.85)))
        Spacer(Modifier.empty.height(16))
        ChoiceLine(
            name: nil,
            value: okLabel,
            detail: nil,
            onClick: onOk,
            modifier: Modifier.empty.focusRequester(ok),
        )
        // Refused in touch mode, so nothing is lit under a finger.
        LaunchedEffect(runOnce) { _ in _ = await ok.requestWhenReady() }
    }
}
