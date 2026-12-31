import SwiftMultiplatform
import SwiftMultiplatformRuntime

// The app's own search field. The library has a `GlassSearchField` too; this one has the mic, the listening glow and the app's focus rules.

public let searchDefaultWidth: CGFloat = 480
public let searchDefaultHeight: CGFloat = 40
private let voiceRed = Color(0xFFFF3B47)
private let micSize: CGFloat = 30
private let innerWidth: CGFloat = 380
private let innerHeight: CGFloat = 30
private let openMillis = 260
/// The glow's layers, each a little larger and fainter.
private let glowLayers = 10
private let glowSpread: CGFloat = 3
private let glowAlpha: Float = 0.07
private let listeningEdge: CGFloat = 1.5
private let searchTextSize: CGFloat = 14

/// A glass search control. Collapsed it is a search icon. Pressed, it widens into a text field with a mic button on its left. Focus leaving
/// the whole control while the text is empty collapses it.
///
/// D-pad: Left at the start of the text moves to the mic; Right from the mic returns to the text.
///
/// `startExpanded`: starts open, for when search is shown in place of the tray. `onClose`: the field collapsed (focus left while empty).
/// `listening`: voice input is on, so the field glows red and the mic pulses. `expandedWidth`: width when open; nil fills the width it's
/// given (the tray uses this to match its own size). `height`: open or closed; nil fills the height it's given.
@Composable
public func HourGlassSearchField(hazeState: HazeState, query: String, onQueryChange: @escaping (String) -> Void, modifier: Modifier = .empty,
                                 onVoiceClick: @escaping () -> Void = {}, onSubmit: @escaping (String) -> Void = { _ in },
                                 startExpanded: Bool = false, onClose: @escaping () -> Void = {}, listening: Bool = false,
                                 expandedWidth: CGFloat? = searchDefaultWidth, height: CGFloat? = searchDefaultHeight, showsMic: Bool = true) {
    PlatformSearchField(query: query, onQueryChange: onQueryChange, onSubmit: onSubmit, modifier: modifier) {
        OwnSearchField(hazeState: hazeState, query: query, onQueryChange: onQueryChange, modifier: modifier, onVoiceClick: onVoiceClick,
                       onSubmit: onSubmit, startExpanded: startExpanded, onClose: onClose, listening: listening,
                       expandedWidth: expandedWidth, height: height, showsMic: showsMic)
    }
}

/// `typed`: by a finger or a mouse. `atOnce`: where opening search is meant to start typing. Never with a remote, whose keyboard would take
/// the D-pad.
@Composable
private func howTypingStarts() -> (typed: Bool, atOnce: Bool) {
    let remote = LocalInputStyle.current == .remote
    return (!remote && LocalInputModeManager.current.inputMode == .touch, !remote && openingSearchStartsTyping)
}

/// The app's own field.
@Composable
private func OwnSearchField(hazeState: HazeState, query: String, onQueryChange: @escaping (String) -> Void, modifier: Modifier,
                            onVoiceClick: @escaping () -> Void, onSubmit: @escaping (String) -> Void, startExpanded: Bool,
                            onClose: @escaping () -> Void, listening: Bool, expandedWidth: CGFloat?, height: CGFloat?, showsMic: Bool) {
    let expanded = remember { mutableStateOf(startExpanded) }
    // Collapse only after the control has had focus and then lost it, not on the swap-in.
    let hadFocus = remember { mutableStateOf(false) }
    let groupHasFocus = remember { mutableStateOf(false) }
    let scope = rememberCoroutineScope()
    let textRequester = remember { FocusRequester() }
    let micRequester = remember { FocusRequester() }
    let editRequester = remember { FocusRequester() }
    let keyboard = LocalSoftwareKeyboardController.current
    let colors = LocalGlassColors.current
    let (typed, atOnce) = howTypingStarts()
    // 0 = closed (a circle), 1 = open. Read only while measuring, so opening and closing doesn't recompose.
    let open = animateFloatState(expanded.value ? 1 : 0, animationSpec: .tween(durationMillis: openMillis))
    // Text plus cursor, so Left can tell when the cursor is at the start. Outside changes (voice) replace what's shown without writing state
    // during composition: typing writes `edited`.
    let edited = remember { mutableStateOf(TextFieldValue(text: query, selection: TextRange(query.utf16.count))) }
    let field = edited.value.text == query ? edited.value : TextFieldValue(text: query, selection: TextRange(query.utf16.count))
    // On a TV the on-screen keyboard takes over the D-pad while it is up. So opening search focuses the field without typing; OK on the
    // field starts typing (and shows the keyboard). Left reaches the mic.
    let editing = remember { mutableStateOf(false) }
    // The closed button shows it has the focus: filled as the mic is.
    let closedSource = remember { MutableInteractionSource() }
    let closedLit = isLit(closedSource)
    let isExpanded = expanded.value
    let isEditing = editing.value

    LaunchedEffect(isExpanded) { _ in
        // A finger or a mouse starts typing at once; refused focus would leave the field waiting for a second tap.
        guard isExpanded else { return }
        if atOnce || (typed && !startExpanded) { editing.value = true } else { _ = await textRequester.requestWhenReady() }
    }
    LaunchedEffect(isEditing) { _ in
        guard isEditing else { return }
        _ = await editRequester.requestWhenReady()
        _ = try? await withFrameNanos { _ in }
        keyboard?.show()
    }

    // Listening glow: a soft red bloom that breathes around the field, fading in and out with `listening`. Both are kept as State and read
    // only while drawing, so the pulse never recomposes the field.
    let glowIn = animateFloatState(listening ? 1 : 0, animationSpec: .tween(durationMillis: 300))
    // Recomposes only when the glow starts or ends, not on every frame of its fade.
    let glowing = remember { derivedStateOf { glowIn.value > 0 } }.value
    // The pulse only exists while there's something to pulse: an infinite animation that's read while drawing redraws the field every frame,
    // however faint the glow.
    let pulse = listening || glowing ? rememberPulse() : nil

    Box(modifier) {
        if glowing {
            Box(Modifier.empty.matchParentSize().drawBehind { draw in
                let radius = draw.size.height / 2
                // Stacked translucent rounded rects, each a little larger and fainter: a cheap glow.
                let pulseNow = pulse?.value ?? 1
                let spread = glowSpread * CGFloat(pulseNow)
                let alpha = glowAlpha * glowIn.value * pulseNow
                for layer in stride(from: glowLayers, through: 1, by: -1) {
                    let grow = CGFloat(layer) * spread
                    draw.drawRoundRect(voiceRed.copy(alpha: alpha), topLeft: CGPoint(x: -grow, y: -grow),
                                       size: CGSize(width: draw.size.width + grow * 2, height: draw.size.height + grow * 2),
                                       cornerRadius: radius + grow)
                }
            }) {}
        }
        // Fully round ends at any height.
        let shape = Shape.circle
        let sized = Modifier.empty
            // Size worked out while measuring: closed is a circle as wide as it is tall, open is `expandedWidth` (or all the width it's
            // given). The animation skips composition.
            .layout { child, constraints in
                let fieldHeight = height.map { min(max($0, constraints.minH), constraints.maxH) }
                    ?? (constraints.maxH.isFinite ? constraints.maxH : searchDefaultHeight)
                let full = expandedWidth ?? (constraints.maxW.isFinite ? constraints.maxW : searchDefaultWidth)
                let wanted = fieldHeight + (full - fieldHeight) * CGFloat(open.value)
                let fieldWidth = min(max(wanted.rounded(), constraints.minW), constraints.maxW)
                let placeable = child.measure(Constraints(minW: fieldWidth, maxW: fieldWidth, minH: fieldHeight, maxH: fieldHeight))
                return SwiftMultiplatform.layout(fieldWidth, fieldHeight) { _ in placeable.place(x: 0, y: 0) }
            }
            .clip(shape)
            .hourGlass(hazeState, shape: shape, tint: colors.tint(colors.isDark ? 0.2 : 0.3), blurRadius: 6, borderAlpha: 0.3)
            // The listening edge: drawn (not a border modifier) so the pulse is read while drawing only.
            .drawWithContent { draw in
                draw.drawContent()
                let alpha = glowIn.value * (pulse?.value ?? 1)
                if alpha > 0 {
                    draw.drawRoundRect(voiceRed.copy(alpha: alpha), topLeft: CGPoint(x: listeningEdge / 2, y: listeningEdge / 2),
                                       size: CGSize(width: draw.size.width - listeningEdge, height: draw.size.height - listeningEdge),
                                       cornerRadius: draw.size.height / 2, style: .stroke(width: listeningEdge))
                }
            }
            .focusGroup()
            // Collapse when focus leaves the whole control (moving between mic and text does not count).
            .onFocusChanged { state in
                groupHasFocus.value = state.hasFocus
                if state.hasFocus {
                    hadFocus.value = true
                } else if hadFocus.value && expanded.value {
                    // Moving between the mic and the field passes through a brief "no focus" state. Wait a frame and only collapse if focus
                    // really left the control.
                    scope.launch {
                        _ = try? await withFrameNanos { _ in }
                        if !groupHasFocus.value && expanded.value && query.isEmpty {
                            hadFocus.value = false
                            expanded.value = false
                            onClose()
                        }
                    }
                }
            }
            .drawBehind { draw in
                if closedLit && !expanded.value { draw.drawRect(Color(1, 1, 1, 0.3)) }
            }
            .clickable(interactionSource: closedSource, indication: pressIndication(), enabled: !isExpanded) { expanded.value = true }
            .padding(horizontal: 6)
        Row(sized, verticalAlignment: .center) {
            // Voice sits on the left, before the search icon and the text.
            AnimatedVisibility(isExpanded, enter: expandHorizontally(animationSpec: .tween(durationMillis: openMillis))
                                   + fadeIn(animationSpec: .tween(durationMillis: 200)),
                               exit: shrinkHorizontally(animationSpec: .tween(durationMillis: 200))
                                   + fadeOut(animationSpec: .tween(durationMillis: 120))) { _ in
                // Left out where there is no speech recogniser to press it for.
                if showsMic { SearchMic(listening: listening, pulse: pulse, requester: micRequester, onClick: onVoiceClick) }
            }
            SearchIcon(modifier: Modifier.empty.padding(start: 4))
            AnimatedVisibility(isExpanded, enter: expandHorizontally(animationSpec: .tween(durationMillis: openMillis))
                                   + fadeIn(animationSpec: .tween(durationMillis: 200)),
                               exit: shrinkHorizontally(animationSpec: .tween(durationMillis: 200))
                                   + fadeOut(animationSpec: .tween(durationMillis: 120))) { _ in
                SearchText(field: field, edited: edited, query: query, editing: editing, typed: typed, textRequester: textRequester,
                           editRequester: editRequester, micRequester: showsMic ? micRequester : nil, onQueryChange: onQueryChange, onSubmit: onSubmit)
            }
        }
    }
}

@Composable
private func SearchMic(listening: Bool, pulse: InfiniteTransitionAnimationState<Float>?, requester: FocusRequester,
                       onClick: @escaping () -> Void) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    Box(Modifier.empty
        .padding(end: 4)
        .size(micSize)
        .clip(.circle)
        .focusRequester(requester)
        .clickable(interactionSource: source, indication: pressIndication(), role: .button, onClick: onClick)
        // Pulse read while drawing, so the mic doesn't recompose every frame while listening.
        .drawBehind { draw in
            if listening {
                draw.drawRect(voiceRed.copy(alpha: 0.55 + 0.35 * (pulse?.value ?? 1)))
            } else if lit {
                draw.drawRect(Color(1, 1, 1, 0.3))
            }
        }
        .semantics { $0.contentDescription = "Voice search" }, contentAlignment: .center) {
        MicIcon()
    }
}

/// The field "button": the focus stop the D-pad lands on. OK on it starts typing.
@Composable
private func SearchText(field: TextFieldValue, edited: MutableState<TextFieldValue>, query: String, editing: MutableState<Bool>,
                        typed: Bool, textRequester: FocusRequester, editRequester: FocusRequester, micRequester: FocusRequester?,
                        onQueryChange: @escaping (String) -> Void, onSubmit: @escaping (String) -> Void) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    let keyboard = LocalSoftwareKeyboardController.current
    let ink = LocalGlassColors.current.onGlass
    let style = LocalAppTypography.current.bodyLarge.copy(color: ink, fontSize: .sp(searchTextSize))
    let shape = Shape.rounded(innerHeight / 2)
    Box(Modifier.empty
        .padding(start: 4)
        .width(innerWidth)
        .height(innerHeight)
        .clip(shape)
        .focusRequester(textRequester)
        .clickable(interactionSource: source, indication: pressIndication()) { editing.value = true }
        .background(lit ? Color(1, 1, 1, 0.18) : Color(0x00000000))
        .padding(horizontal: 8), contentAlignment: .centerStart) {
        BasicTextField(value: field, onValueChange: { next in
                           edited.value = next
                           if next.text != query { onQueryChange(next.text) }
                       },
                       modifier: Modifier.empty
                           .fillMaxWidth()
                           // With keys, only focusable while typing, so the D-pad never lands in it (and pops the keyboard) by accident.
                           // A finger or a mouse goes straight into it.
                           .focusProperties { $0.canFocus = editing.value || typed }
                           .focusRequester(editRequester)
                           .onFocusChanged { state in if state.isFocused != editing.value { editing.value = state.isFocused } }
                           // While typing with the keyboard hidden, Left at the start of the text goes to the mic.
                           .onPreviewKeyEvent { event in
                               if let micRequester, event.type == .KeyDown && event.key == Key.DirectionLeft && field.selection.collapsed
                                    && field.selection.start == 0 {
                                   return micRequester.requestFocus()
                               }
                               return false
                           },
                       textStyle: style,
                       keyboardOptions: KeyboardOptions(imeAction: .search),
                       // Any confirm key submits (a TV keyboard sends Done or Go as often as Search), with the field's own text so the last
                       // letter typed is never missed. Then typing ends: the keyboard goes and focus is back on the field, where Down
                       // reaches the results.
                       keyboardActions: searchKeyboardActions {
                           onSubmit(edited.value.text)
                           keyboard?.hide()
                           editing.value = false
                           _ = textRequester.requestFocus()
                       },
                       singleLine: true, cursorBrush: .solid(ink))
    }
}

private func searchKeyboardActions(_ action: @escaping () -> Void) -> KeyboardActions {
    KeyboardActions(onDone: action, onGo: action, onNext: action, onSearch: action, onSend: action)
}

/// The glow's breathing, 0.6 to 1 and back.
@Composable
private func rememberPulse() -> InfiniteTransitionAnimationState<Float> {
    rememberInfiniteTransition(label: "VoicePulse").animateFloat(
        initialValue: 0.6, targetValue: 1,
        animationSpec: infiniteRepeatable(tween(durationMillis: 700, easing: FastOutSlowInEasing), repeatMode: .reverse))
}
