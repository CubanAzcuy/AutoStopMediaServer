import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let fieldCorner: CGFloat = 12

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
@Composable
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
        modifier: modifier,
        label: label,
        placeholder: placeholder,
        supportingText: supportingText,
        errorText: errorText,
        enabled: enabled,
        secure: visualTransformation != nil,
        keyboardOptions: keyboardOptions,
        onImeAction: onImeAction,
    ) {
        OwnTextField(
            value: value,
            onValueChange: onValueChange,
            modifier: modifier,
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
        )
    }
}

/// What `OwnTextField` keeps between compositions.
private final class TextFieldState {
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
    modifier: Modifier = .empty,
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

/// The field's box: its fill and edge by what it is doing, and the small lift under a remote's
/// focus.
@Composable
private func fieldSurface(
    isError: Bool,
    lit: Bool,
    isEditing: Bool,
    textFocused: Bool,
    remote: Bool,
    ink: Color,
    height: CGFloat,
) -> Modifier {
    let active = lit || isEditing || textFocused
    let fill = animateValueAsState(
        ink.copy(alpha: isEditing || textFocused ? 0.16 : lit ? 0.12 : 0.06),
        converter: .color,
        animationSpec: .tween(durationMillis: 150),
    )
    let edge = animateValueAsState(
        isError ? HourGlassTextFieldDefaults.errorColor : ink.copy(alpha: active ? 0.9 : 0.18),
        converter: .color,
        animationSpec: .tween(durationMillis: 150),
    )
    let edgeWidth: CGFloat = active || isError ? 2 : 1
    let lift = animateFloatState(remote && lit && !isEditing ? 1.02 : 1)
    let shape = HourGlassTextFieldDefaults.shape
    return Modifier.empty
        .fillMaxWidth()
        .height(height)
        .graphicsLayer {
            $0.scaleX = CGFloat(lift.value)
            $0.scaleY = CGFloat(lift.value)
        }
        .clip(shape)
        // Fill and edge are read only while drawing, so their fades don't recompose the field.
        .drawBehind { scope in
            scope.drawRect(fill.value)
            scope.drawRoundRect(
                edge.value,
                topLeft: CGPoint(x: edgeWidth / 2, y: edgeWidth / 2),
                size: CGSize(
                    width: scope.size.width - edgeWidth,
                    height: scope.size.height - edgeWidth,
                ),
                cornerRadius: fieldCorner - edgeWidth / 2,
                style: .stroke(width: edgeWidth),
            )
        }
}

/// The text itself, over its placeholder.
@Composable
private func FieldText(
    _ state: TextFieldState,
    value: String,
    onValueChange: @escaping (String) -> Void,
    placeholder: String?,
    enabled: Bool,
    remote: Bool,
    ink: Color,
    keyboardOptions: KeyboardOptions,
    visualTransformation: VisualTransformation?,
    onImeAction: (() -> Void)?,
) {
    let keyboard = LocalSoftwareKeyboardController.current
    let style = LocalAppTypography.current.bodyLarge.copy(color: ink)
    if value.isEmpty, let placeholder {
        BasicText(
            placeholder,
            style: style.copy(color: ink.copy(alpha: 0.4)),
            overflow: .ellipsis,
            maxLines: 1,
        )
    }
    BasicTextField(
        value: value,
        onValueChange: onValueChange,
        modifier: fieldInput(state, enabled: enabled, remote: remote),
        enabled: enabled,
        textStyle: style,
        keyboardOptions: keyboardOptions,
        keyboardActions: fieldKeyboardActions {
            state.returnFocus.value = remote
            state.editing.value = false
            keyboard?.hide()
            onImeAction?()
        },
        singleLine: true,
        visualTransformation: visualTransformation,
        cursorBrush: .solid(ink),
    )
}

@Composable
private func fieldInput(_ state: TextFieldState, enabled: Bool, remote: Bool) -> Modifier {
    let keyboard = LocalSoftwareKeyboardController.current
    let focusManager = LocalFocusManager.current
    let typed = Modifier.empty
        .fillMaxWidth()
        // With a remote, only focusable while typing, so passing over the field never opens the
        // keyboard.
        .focusProperties { $0.canFocus = enabled && (!remote || state.editing.value) }
        .focusRequester(state.inner)
        .onFocusChanged { focus in
            state.textFocused.value = focus.isFocused
            if !focus.isFocused && state.editing.value { state.editing.value = false }
        }
    return remote
        ? typed.onPreviewKeyEvent { event in
            fieldKey(event, keyboard: keyboard, focusManager: focusManager, editing: state.editing)
        }
        : typed
}

private func fieldKeyboardActions(_ action: @escaping () -> Void) -> KeyboardActions {
    KeyboardActions(onDone: action, onGo: action, onNext: action, onSearch: action, onSend: action)
}

/// While typing with a remote: OK brings back a keyboard closed with Back, up and down stop typing
/// and move on.
private func fieldKey(
    _ event: KeyEvent,
    keyboard: SoftwareKeyboardController?,
    focusManager: FocusManager,
    editing: MutableState<Bool>,
) -> Bool {
    if event.type != .KeyDown { return false }
    switch event.key {
        case Key.DirectionCenter, Key.Enter:
            keyboard?.show()
            return true
        case Key.DirectionUp, Key.DirectionDown:
            editing.value = false
            keyboard?.hide()
            focusManager.moveFocus(event.key == Key.DirectionUp ? .up : .down)
            return true
        default:
            return false
    }
}
