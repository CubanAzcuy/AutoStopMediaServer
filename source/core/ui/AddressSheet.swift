import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// A sheet asking for a web address: `title`, what to enter (`message`), the field (`address`,
/// labelled `label`), and a button (`submitLabel`) that sends it. `notice`: what happened after
/// ("Looking it up…", or why the address won't do). The field has focus when it opens.
@Composable
public func AddressSheet(
    title: String,
    message: String,
    address: String,
    label: String,
    submitLabel: String,
    notice: String?,
    onAddressChange: @escaping (String) -> Void,
    onSubmit: @escaping () -> Void,
    onDismiss: @escaping () -> Void,
) {
    HourGlassSheet(onDismiss: onDismiss) {
        let ink = LocalGlassColors.current.onGlass
        let typography = LocalAppTypography.current
        let field = remember { FocusRequester() }
        BasicText(title, style: typography.headlineSmall.copy(color: ink))
        BasicText(message, style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.85)))
        Spacer(Modifier.empty.height(16))
        HourGlassTextField(
            value: address,
            onValueChange: onAddressChange,
            modifier: Modifier.empty.fillMaxWidth().focusRequester(field),
            label: label,
            keyboardOptions: KeyboardOptions(keyboardType: .uri, imeAction: .go),
            onImeAction: onSubmit,
        )
        Spacer(Modifier.empty.height(12))
        PlatformButton(submitLabel, onClick: onSubmit, modifier: Modifier.empty.fillMaxWidth()) {
            HourGlassRow(onClick: onSubmit, contentAlignment: .center) { rowInk in
                BasicText(submitLabel, style: typography.labelLarge.copy(color: rowInk))
            }
        }
        if let notice {
            Spacer(Modifier.empty.height(12))
            BasicText(notice, style: typography.bodyMedium.copy(color: ink))
        }
        LaunchedEffect(runOnce) { _ in _ = await field.requestWhenReady() }
    }
}
