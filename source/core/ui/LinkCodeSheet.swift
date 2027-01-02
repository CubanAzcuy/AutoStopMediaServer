import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let linkCodeQrSize: CGFloat = 160

/// Linking another service by a code entered on a phone: `title`, `message`, then (while there's
/// one) the `code` large with a QR code of `url` beside it, and one button, `actionLabel` (Cancel,
/// Try again; focused). Back is `onClose`.
@Composable
public func LinkCodeSheet(
    title: String,
    message: String,
    code: String?,
    url: String?,
    actionLabel: String,
    onAction: @escaping () -> Void,
    onClose: @escaping () -> Void,
) {
    HourGlassSheet(onDismiss: onClose) {
        let ink = LocalGlassColors.current.onGlass
        let typography = LocalAppTypography.current
        let action = remember { FocusRequester() }
        BasicText(title, style: typography.headlineSmall.copy(color: ink))
        BasicText(message, style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.85)))
        if let code {
            Spacer(Modifier.empty.height(16))
            Row(spacing: 24, verticalAlignment: .center) {
                if let url { QrCode(url, size: linkCodeQrSize) }
                BasicText(
                    code,
                    style: typography.displaySmall.copy(color: ink, fontFamily: .Monospace),
                )
            }
        }
        Spacer(Modifier.empty.height(16))
        PlatformButton(actionLabel, onClick: onAction, modifier: Modifier.empty.fillMaxWidth()) {
            ChoiceLine(
                name: nil,
                value: actionLabel,
                detail: nil,
                onClick: onAction,
                modifier: Modifier.empty.focusRequester(action),
            )
        }
        LaunchedEffect(runOnce) { _ in _ = await action.requestWhenReady() }
    }
}
