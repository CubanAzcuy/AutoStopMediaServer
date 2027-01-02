import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// The mic and the text of `HourGlassSearchField`.

private let micSize: CGFloat = 30
private let innerWidth: CGFloat = 380
private let innerHeight: CGFloat = 30
private let searchTextSize: CGFloat = 14

/// The mic button left of the text.
@Composable
func SearchMic(
    listening: Bool,
    pulse: InfiniteTransitionAnimationState<Float>?,
    requester: FocusRequester,
    onClick: @escaping () -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    Box(
        Modifier.empty
            .padding(end: 4)
            .size(micSize)
            .clip(.circle)
            .focusRequester(requester)
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                role: .button,
                onClick: onClick,
            )
            // Pulse read while drawing, so the mic doesn't recompose every frame while listening.
            .drawBehind { draw in
                if listening {
                    draw.drawRect(voiceRed.copy(alpha: 0.55 + 0.35 * (pulse?.value ?? 1)))
                } else if lit {
                    draw.drawRect(Color(1, 1, 1, 0.3))
                }
            }
            .semantics { $0.contentDescription = "Voice search" },
        contentAlignment: .center,
    ) {
        MicIcon()
    }
}

/// The field "button": the focus stop the D-pad lands on. OK on it starts typing.
@Composable
func SearchText(
    _ state: SearchFieldState,
    field: TextFieldValue,
    query: String,
    typed: Bool,
    showsMic: Bool,
    onQueryChange: @escaping (String) -> Void,
    onSubmit: @escaping (String) -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    let ink = LocalGlassColors.current.onGlass
    let style = LocalAppTypography.current.bodyLarge.copy(
        color: ink,
        fontSize: .sp(searchTextSize),
    )
    let shape = Shape.rounded(innerHeight / 2)
    Box(
        Modifier.empty
            .padding(start: 4)
            .width(innerWidth)
            .height(innerHeight)
            .clip(shape)
            .focusRequester(state.textRequester)
            .clickable(interactionSource: source, indication: pressIndication()) {
                state.editing.value = true
            }
            .background(lit ? Color(1, 1, 1, 0.18) : Color(0x0000_0000))
            .padding(horizontal: 8),
        contentAlignment: .centerStart,
    ) {
        SearchInput(
            state,
            field: field,
            query: query,
            typed: typed,
            showsMic: showsMic,
            style: style,
            onQueryChange: onQueryChange,
            onSubmit: onSubmit,
        )
    }
}

/// The text itself.
@Composable
private func SearchInput(
    _ state: SearchFieldState,
    field: TextFieldValue,
    query: String,
    typed: Bool,
    showsMic: Bool,
    style: TextStyle,
    onQueryChange: @escaping (String) -> Void,
    onSubmit: @escaping (String) -> Void,
) {
    let keyboard = LocalSoftwareKeyboardController.current
    let ink = LocalGlassColors.current.onGlass
    let micRequester = showsMic ? state.micRequester : nil
    BasicTextField(
        value: field,
        onValueChange: { next in
            state.edited.value = next
            if next.text != query { onQueryChange(next.text) }
        },
        modifier: inputModifier(state, field: field, typed: typed, micRequester: micRequester),
        textStyle: style,
        keyboardOptions: KeyboardOptions(imeAction: .search),
        // Any confirm key submits (a TV keyboard sends Done or Go as often as Search), with the
        // field's own text so the last letter typed is never missed. Then typing ends: the keyboard
        // goes and focus is back on the field, where Down reaches the results.
        keyboardActions: searchKeyboardActions {
            onSubmit(state.edited.value.text)
            keyboard?.hide()
            state.editing.value = false
            _ = state.textRequester.requestFocus()
        },
        singleLine: true,
        cursorBrush: .solid(ink),
    )
}

private func inputModifier(
    _ state: SearchFieldState,
    field: TextFieldValue,
    typed: Bool,
    micRequester: FocusRequester?,
) -> Modifier {
    Modifier.empty
        .fillMaxWidth()
        // With keys, only focusable while typing, so the D-pad never lands in it (and pops the
        // keyboard) by accident. A finger or a mouse goes straight into it.
        .focusProperties { $0.canFocus = state.editing.value || typed }
        .focusRequester(state.editRequester)
        .onFocusChanged { focus in
            if focus.isFocused != state.editing.value { state.editing.value = focus.isFocused }
        }
        // While typing with the keyboard hidden, Left at the start of the text goes to the mic.
        .onPreviewKeyEvent { event in
            if let micRequester,
                event.type == .KeyDown && event.key == Key.DirectionLeft
                    && field.selection.collapsed && field.selection.start == 0
            {
                return micRequester.requestFocus()
            }
            return false
        }
}

private func searchKeyboardActions(_ action: @escaping () -> Void) -> KeyboardActions {
    KeyboardActions(onDone: action, onGo: action, onNext: action, onSearch: action, onSend: action)
}

/// The glow's breathing, 0.6 to 1 and back.
@Composable
func rememberPulse() -> InfiniteTransitionAnimationState<Float> {
    rememberInfiniteTransition(label: "VoicePulse")
        .animateFloat(
            initialValue: 0.6,
            targetValue: 1,
            animationSpec: infiniteRepeatable(
                tween(durationMillis: 700, easing: FastOutSlowInEasing),
                repeatMode: .reverse,
            ),
        )
}
