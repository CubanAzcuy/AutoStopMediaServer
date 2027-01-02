import SwiftMultiplatform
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
    let typography = LocalAppTypography.current
    let isError = errorText != nil
    let outer = remember { FocusRequester() }
    let inner = remember { FocusRequester() }
    let keyboard = LocalSoftwareKeyboardController.current
    let focusManager = LocalFocusManager.current
    let source = remember { MutableInteractionSource() }
    let textFocused = remember { mutableStateOf(false) }
    let editing = remember { mutableStateOf(false) }
    // The keyboard's action key: focus goes back to the field once it can take it again.
    let returnFocus = remember { mutableStateOf(false) }
    let isEditing = editing.value

    FieldTypingEffect(
        isEditing: isEditing,
        remote: remote,
        inner: inner,
        outer: outer,
        keyboard: keyboard,
        returnFocus: returnFocus,
    )

    let lit = isLit(source)
    let resting = fieldSurface(
        isError: isError,
        lit: lit,
        isEditing: isEditing,
        textFocused: textFocused.value,
        remote: remote,
        ink: ink,
        height: height,
    )

    Column(modifier.graphicsLayer { $0.alpha = enabled ? 1 : 0.5 }, spacing: 6) {
        if let label {
            BasicText(
                label,
                modifier: Modifier.empty.padding(start: 4),
                style: typography.labelMedium.copy(
                    color: isError ? HourGlassTextFieldDefaults.errorColor : ink.copy(alpha: 0.75)
                ),
            )
        }
        // With a remote the row is the focus stop; otherwise the text itself is, and the row only
        // shows the pointer over it.
        let stop =
            remote
            ? resting.focusRequester(outer)
                .focusProperties { $0.canFocus = enabled }
                .clickable(
                    interactionSource: source,
                    indication: nil,
                    enabled: enabled && !isEditing,
                ) { editing.value = true }
            : resting.hoverable(source)
        Row(stop.padding(horizontal: 14), spacing: 10, verticalAlignment: .center) {
            leadingIcon?()
            Box(Modifier.empty.weight(1), contentAlignment: .centerStart) {
                FieldText(
                    value: value,
                    onValueChange: onValueChange,
                    placeholder: placeholder,
                    enabled: enabled,
                    remote: remote,
                    ink: ink,
                    inner: inner,
                    textFocused: textFocused,
                    editing: editing,
                    returnFocus: returnFocus,
                    keyboard: keyboard,
                    focusManager: focusManager,
                    keyboardOptions: keyboardOptions,
                    visualTransformation: visualTransformation,
                    onImeAction: onImeAction,
                )
            }
            trailingIcon?()
        }
        if let below = errorText ?? supportingText {
            BasicText(
                below,
                modifier: Modifier.empty.padding(start: 4),
                style: typography.bodySmall.copy(
                    color: isError ? HourGlassTextFieldDefaults.errorColor : ink.copy(alpha: 0.6)
                ),
            )
        }
    }
}

/// OK on the field: move focus into the text, then show the keyboard, which needs a frame after the
/// focus.
@Composable
private func FieldTypingEffect(
    isEditing: Bool,
    remote: Bool,
    inner: FocusRequester,
    outer: FocusRequester,
    keyboard: SoftwareKeyboardController?,
    returnFocus: MutableState<Bool>,
) {
    LaunchedEffect(isEditing) { _ in
        guard remote else { return }
        if isEditing {
            inner.requestFocus()
            _ = try? await withFrameNanos { _ in }
            keyboard?.show()
        } else if returnFocus.value {
            // Only now: while editing, the field's own focus target is off.
            _ = await outer.requestWhenReady()
            returnFocus.value = false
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
    value: String,
    onValueChange: @escaping (String) -> Void,
    placeholder: String?,
    enabled: Bool,
    remote: Bool,
    ink: Color,
    inner: FocusRequester,
    textFocused: MutableState<Bool>,
    editing: MutableState<Bool>,
    returnFocus: MutableState<Bool>,
    keyboard: SoftwareKeyboardController?,
    focusManager: FocusManager,
    keyboardOptions: KeyboardOptions,
    visualTransformation: VisualTransformation?,
    onImeAction: (() -> Void)?,
) {
    let style = LocalAppTypography.current.bodyLarge.copy(color: ink)
    if value.isEmpty, let placeholder {
        BasicText(
            placeholder,
            style: style.copy(color: ink.copy(alpha: 0.4)),
            overflow: .ellipsis,
            maxLines: 1,
        )
    }
    let typed = Modifier.empty
        .fillMaxWidth()
        // With a remote, only focusable while typing, so passing over the field never opens the
        // keyboard.
        .focusProperties { $0.canFocus = enabled && (!remote || editing.value) }
        .focusRequester(inner)
        .onFocusChanged { state in
            textFocused.value = state.isFocused
            if !state.isFocused && editing.value { editing.value = false }
        }
    let keyed =
        remote
        ? typed.onPreviewKeyEvent { event in
            fieldKey(event, keyboard: keyboard, focusManager: focusManager, editing: editing)
        }
        : typed
    BasicTextField(
        value: value,
        onValueChange: onValueChange,
        modifier: keyed,
        enabled: enabled,
        textStyle: style,
        keyboardOptions: keyboardOptions,
        keyboardActions: fieldKeyboardActions {
            returnFocus.value = remote
            editing.value = false
            keyboard?.hide()
            onImeAction?()
        },
        singleLine: true,
        visualTransformation: visualTransformation,
        cursorBrush: .solid(ink),
    )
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
