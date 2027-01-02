import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

let fieldCorner: CGFloat = 12

public enum HourGlassTextFieldDefaults {
    /// Square-ish corners: rounder than Material's 4, flatter than the pill buttons.
    public static let shape = Shape.rounded(fieldCorner)
    public static let height: CGFloat = 48
    public static let errorColor = Color(0xFFFF_6B6B)
}

/// A text field for use inside a glass container. It doesn't blur again: a slightly lighter inset,
/// with the `label` above and the `supportingText` (or `errorText`) below.
///
/// With a remote the field is a focus stop like a button; passing over it doesn't open the
/// keyboard. OK starts typing. The keyboard's action key stops typing, gives the field the focus
/// back and calls `onImeAction`. With touch or a pointer a tap just starts typing.
@Composable  // composelint:ignore ModifierNotUsedAtRoot, ModifierReused - one is drawn
public func HourGlassTextField(
    value: String,
    onValueChange: @escaping (String) -> Void,
    modifier: Modifier = .empty,
    label: String? = nil,
    placeholder: String? = nil,
    supportingText: String? = nil,
    errorText: String? = nil,
    enabled: Bool = true,
    leadingIcon: (() -> Void)? = nil,
    trailingIcon: (() -> Void)? = nil,
    visualTransformation: VisualTransformation? = nil,
    keyboardOptions: KeyboardOptions = .Default,
    onImeAction: (() -> Void)? = nil,
    height: CGFloat = HourGlassTextFieldDefaults.height,
) {
    PlatformTextField(
        value: value,
        onValueChange: onValueChange,
        label: label,
        placeholder: placeholder,
        supportingText: supportingText,
        errorText: errorText,
        enabled: enabled,
        secure: visualTransformation != nil,
        keyboardOptions: keyboardOptions,
        modifier: modifier,
        onImeAction: onImeAction,
    ) {
        OwnTextField(
            value: value,
            onValueChange: onValueChange,
            label: label,
            placeholder: placeholder,
            supportingText: supportingText,
            errorText: errorText,
            enabled: enabled,
            leadingIcon: leadingIcon,
            trailingIcon: trailingIcon,
            visualTransformation: visualTransformation,
            keyboardOptions: keyboardOptions,
            onImeAction: onImeAction,
            height: height,
            modifier: modifier,
        )
    }
}

/// What `OwnTextField` keeps between compositions.
final class TextFieldState {
    let outer = FocusRequester()
    let inner = FocusRequester()
    let textFocused = mutableStateOf(false)
    let editing = mutableStateOf(false)
    // The keyboard's action key: focus goes back to the field once it can take it again.
    let returnFocus = mutableStateOf(false)
}

/// The app's own field.
@Composable
private func OwnTextField(
    value: String,
    onValueChange: @escaping (String) -> Void,
    label: String?,
    placeholder: String?,
    supportingText: String?,
    errorText: String?,
    enabled: Bool,
    leadingIcon: (() -> Void)?,
    trailingIcon: (() -> Void)?,
    visualTransformation: VisualTransformation?,
    keyboardOptions: KeyboardOptions,
    onImeAction: (() -> Void)?,
    height: CGFloat,
    modifier: Modifier = .empty,
) {
    let remote = LocalInputStyle.current == .remote
    let ink = LocalGlassColors.current.onGlass
    let isError = errorText != nil
    let state = remember { TextFieldState() }
    let source = remember { MutableInteractionSource() }
    let isEditing = state.editing.value

    FieldTypingEffect(state, isEditing: isEditing, remote: remote)

    let resting = fieldSurface(
        isError: isError,
        lit: isLit(source),
        isEditing: isEditing,
        textFocused: state.textFocused.value,
        remote: remote,
        ink: ink,
        height: height,
    )

    Column(modifier.graphicsLayer { $0.alpha = enabled ? 1 : 0.5 }, spacing: 6) {
        if let label { FieldLabel(label, isError: isError, ink: ink) }
        let stop = fieldStop(resting, state, source: source, remote: remote, enabled: enabled)
        Row(stop.padding(horizontal: 14), spacing: 10, verticalAlignment: .center) {
            leadingIcon?()
            Box(Modifier.empty.weight(1), contentAlignment: .centerStart) {
                FieldText(
                    state,
                    value: value,
                    onValueChange: onValueChange,
                    placeholder: placeholder,
                    enabled: enabled,
                    remote: remote,
                    ink: ink,
                    keyboardOptions: keyboardOptions,
                    visualTransformation: visualTransformation,
                    onImeAction: onImeAction,
                )
            }
            trailingIcon?()
        }
        FieldNote(errorText ?? supportingText, isError: isError, ink: ink)
    }
}

/// With a remote the row is the focus stop; otherwise the text itself is, and the row only shows
/// the pointer over it.
private func fieldStop(
    _ resting: Modifier,
    _ state: TextFieldState,
    source: MutableInteractionSource,
    remote: Bool,
    enabled: Bool,
) -> Modifier {
    remote
        ? resting.focusRequester(state.outer)
            .focusProperties { $0.canFocus = enabled }
            .clickable(
                interactionSource: source,
                indication: nil,
                enabled: enabled && !state.editing.value,
            ) { state.editing.value = true }
        : resting.hoverable(source)
}

@Composable
private func FieldLabel(_ label: String, isError: Bool, ink: Color) {
    BasicText(
        label,
        modifier: Modifier.empty.padding(start: 4),
        style: LocalAppTypography.current.labelMedium.copy(
            color: isError ? HourGlassTextFieldDefaults.errorColor : ink.copy(alpha: 0.75)
        ),
    )
}

/// The error, or the supporting text, under the field.
@Composable
private func FieldNote(_ text: String?, isError: Bool, ink: Color) {
    if let text {
        BasicText(
            text,
            modifier: Modifier.empty.padding(start: 4),
            style: LocalAppTypography.current.bodySmall.copy(
                color: isError ? HourGlassTextFieldDefaults.errorColor : ink.copy(alpha: 0.6)
            ),
        )
    }
}

/// OK on the field: move focus into the text, then show the keyboard, which needs a frame after the
/// focus.
@Composable
private func FieldTypingEffect(_ state: TextFieldState, isEditing: Bool, remote: Bool) {
    let keyboard = LocalSoftwareKeyboardController.current
    LaunchedEffect(isEditing) { _ in
        guard remote else { return }
        if isEditing {
            state.inner.requestFocus()
            _ = try? await withFrameNanos { _ in }
            keyboard?.show()
        } else if state.returnFocus.value {
            // Only now: while editing, the field's own focus target is off.
            _ = await state.outer.requestWhenReady()
            state.returnFocus.value = false
        }
    }
}
