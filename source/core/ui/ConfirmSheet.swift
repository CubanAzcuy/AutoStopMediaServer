import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// "Are you sure?": `title`, `message`, then `cancelLabel` (focused, the safe one) and
/// `confirmLabel`. Back is the same as cancel.
@Composable
public func ConfirmSheet(
    title: String,
    message: String,
    confirmLabel: String,
    cancelLabel: String,
    onConfirm: @escaping () -> Void,
    onDismiss: @escaping () -> Void,
) {
    PlatformAlert(
        title: title,
        message: message,
        cancel: PlatformChoice(cancelLabel, action: onDismiss),
        confirm: PlatformChoice(confirmLabel, action: onConfirm),
    ) {
        OwnConfirmSheet(
            title: title,
            message: message,
            confirmLabel: confirmLabel,
            cancelLabel: cancelLabel,
            onConfirm: onConfirm,
            onDismiss: onDismiss,
        )
    }
}

@Composable
private func OwnConfirmSheet(
    title: String,
    message: String,
    confirmLabel: String,
    cancelLabel: String,
    onConfirm: @escaping () -> Void,
    onDismiss: @escaping () -> Void,
) {
    HourGlassSheet(onDismiss: onDismiss) {
        let ink = LocalGlassColors.current.onGlass
        let typography = LocalAppTypography.current
        let cancel = remember { FocusRequester() }
        BasicText(title, style: typography.headlineSmall.copy(color: ink))
        BasicText(message, style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.85)))
        Spacer(Modifier.empty.height(16))
        Column(Modifier.empty.fillMaxWidth(), spacing: 4) {
            ChoiceLine(
                name: nil,
                value: cancelLabel,
                detail: nil,
                onClick: onDismiss,
                modifier: Modifier.empty.focusRequester(cancel),
            )
            ChoiceLine(name: nil, value: confirmLabel, detail: nil, onClick: onConfirm)
        }
        // Refused in touch mode, so nothing is lit under a finger.
        LaunchedEffect(runOnce) { _ in _ = await cancel.requestWhenReady() }
    }
}
