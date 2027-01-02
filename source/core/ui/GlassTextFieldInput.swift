import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// The text field's surface, its text and what typing into it does.

/// The field's box: its fill and edge by what it is doing, and the small lift under a remote's
/// focus.
@Composable
func fieldSurface(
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
func FieldText(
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
