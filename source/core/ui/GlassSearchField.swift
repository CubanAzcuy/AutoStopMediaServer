import SwiftMultiplatform
import SwiftMultiplatformRuntime

// The app's own search field. The library has a `GlassSearchField` too; this one has the mic, the
// listening glow and the app's focus rules.

public let searchDefaultWidth: CGFloat = 480
public let searchDefaultHeight: CGFloat = 40
let voiceRed = Color(0xFFFF_3B47)
private let openMillis = 260
/// The glow's layers, each a little larger and fainter.
private let glowLayers = 10
private let glowSpread: CGFloat = 3
private let glowAlpha: Float = 0.07
private let listeningEdge: CGFloat = 1.5

/// A glass search control. Collapsed it is a search icon. Pressed, it widens into a text field with
/// a mic button on its left. Focus leaving the whole control while the text is empty collapses it.
///
/// D-pad: Left at the start of the text moves to the mic; Right from the mic returns to the text.
///
/// `startExpanded`: starts open, for when search is shown in place of the tray. `onClose`: the
/// field collapsed (focus left while empty). `listening`: voice input is on, so the field glows red
/// and the mic pulses. `expandedWidth`: width when open; nil fills the width it's given (the tray
/// uses this to match its own size). `height`: open or closed; nil fills the height it's given.
@Composable
public func HourGlassSearchField(
    hazeState: HazeState,
    query: String,
    onQueryChange: @escaping (String) -> Void,
    modifier: Modifier = .empty,
    onVoiceClick: @escaping () -> Void = {},
    onSubmit: @escaping (String) -> Void = { _ in },
    startExpanded: Bool = false,
    onClose: @escaping () -> Void = {},
    listening: Bool = false,
    expandedWidth: CGFloat? = searchDefaultWidth,
    height: CGFloat? = searchDefaultHeight,
    showsMic: Bool = true,
) {
    PlatformSearchField(
        query: query,
        onQueryChange: onQueryChange,
        onSubmit: onSubmit,
        modifier: modifier,
    ) {
        OwnSearchField(
            hazeState: hazeState,
            query: query,
            onQueryChange: onQueryChange,
            modifier: modifier,
            onVoiceClick: onVoiceClick,
            onSubmit: onSubmit,
            startExpanded: startExpanded,
            onClose: onClose,
            listening: listening,
            expandedWidth: expandedWidth,
            height: height,
            showsMic: showsMic,
        )
    }
}

/// `typed`: by a finger or a mouse. `atOnce`: where opening search is meant to start typing. Never
/// with a remote, whose keyboard would take the D-pad.
@Composable
private func howTypingStarts() -> (typed: Bool, atOnce: Bool) {
    let remote = LocalInputStyle.current == .remote
    return (
        !remote && LocalInputModeManager.current.inputMode == .touch,
        !remote && openingSearchStartsTyping,
    )
}

/// The app's own field.
@Composable
private func OwnSearchField(
    hazeState: HazeState,
    query: String,
    onQueryChange: @escaping (String) -> Void,
    modifier: Modifier = .empty,
    onVoiceClick: @escaping () -> Void,
    onSubmit: @escaping (String) -> Void,
    startExpanded: Bool,
    onClose: @escaping () -> Void,
    listening: Bool,
    expandedWidth: CGFloat?,
    height: CGFloat?,
    showsMic: Bool,
) {
    let expanded = remember { mutableStateOf(startExpanded) }
    // Collapse only after the control has had focus and then lost it, not on the swap-in.
    let hadFocus = remember { mutableStateOf(false) }
    let groupHasFocus = remember { mutableStateOf(false) }
    let scope = rememberCoroutineScope()
    let textRequester = remember { FocusRequester() }
    let micRequester = remember { FocusRequester() }
    let editRequester = remember { FocusRequester() }
    let colors = LocalGlassColors.current
    let (typed, atOnce) = howTypingStarts()
    // 0 = closed (a circle), 1 = open. Read only while measuring, so opening and closing doesn't
    // recompose.
    let open = animateFloatState(
        expanded.value ? 1 : 0,
        animationSpec: .tween(durationMillis: openMillis),
    )
    // Text plus cursor, so Left can tell when the cursor is at the start. Outside changes (voice)
    // replace what's shown without writing state during composition: typing writes `edited`.
    let edited = remember {
        mutableStateOf(TextFieldValue(text: query, selection: TextRange(query.utf16.count)))
    }
    let field =
        edited.value.text == query
        ? edited.value : TextFieldValue(text: query, selection: TextRange(query.utf16.count))
    // On a TV the on-screen keyboard takes over the D-pad while it is up. So opening search focuses
    // the field without typing; OK on the field starts typing (and shows the keyboard). Left
    // reaches the mic.
    let editing = remember { mutableStateOf(false) }
    // The closed button shows it has the focus: filled as the mic is.
    let closedSource = remember { MutableInteractionSource() }
    let closedLit = isLit(closedSource)
    let isExpanded = expanded.value
    let isEditing = editing.value
    SearchTypingEffects(
        isExpanded: isExpanded,
        isEditing: isEditing,
        typed: typed,
        atOnce: atOnce,
        startExpanded: startExpanded,
        editing: editing,
        textRequester: textRequester,
        editRequester: editRequester,
    )

    // Listening glow: a soft red bloom that breathes around the field, fading in and out with
    // `listening`. Both are kept as State and read only while drawing, so the pulse never
    // recomposes the field.
    let glowIn = animateFloatState(listening ? 1 : 0, animationSpec: .tween(durationMillis: 300))
    // Recomposes only when the glow starts or ends, not on every frame of its fade.
    let glowing = remember { derivedStateOf { glowIn.value > 0 } }.value
    // The pulse only exists while there's something to pulse: an infinite animation that's read
    // while drawing redraws the field every frame, however faint the glow.
    let pulse = listening || glowing ? rememberPulse() : nil

    Box(modifier) {
        if glowing { SearchGlow(glowIn: glowIn, pulse: pulse) }
        // Fully round ends at any height.
        let shape = Shape.circle
        let sized = searchSized(open: open, expandedWidth: expandedWidth, height: height)
            .clip(shape)
            .hourGlass(
                hazeState,
                shape: shape,
                tint: colors.tint(colors.isDark ? 0.2 : 0.3),
                blurRadius: 6,
                borderAlpha: 0.3,
            )
            .withListeningEdge(glowIn: glowIn, pulse: pulse)
            .focusGroup()
            // Collapse when focus leaves the whole control (moving between mic and text does not
            // count).
            .onFocusChanged { state in
                searchFocusChanged(
                    state.hasFocus,
                    groupHasFocus: groupHasFocus,
                    hadFocus: hadFocus,
                    expanded: expanded,
                    scope: scope,
                    query: query,
                    onClose: onClose,
                )
            }
            .openingOnClick(source: closedSource, lit: closedLit, expanded: expanded)
            .padding(horizontal: 6)
        SearchRow(
            sized,
            field: field,
            edited: edited,
            query: query,
            editing: editing,
            typed: typed,
            isExpanded: isExpanded,
            listening: listening,
            pulse: pulse,
            showsMic: showsMic,
            textRequester: textRequester,
            micRequester: micRequester,
            editRequester: editRequester,
            onVoiceClick: onVoiceClick,
            onQueryChange: onQueryChange,
            onSubmit: onSubmit,
        )
    }
}

/// Opening the field gives it the focus, or starts typing at once; typing shows the keyboard.
@Composable
private func SearchTypingEffects(
    isExpanded: Bool,
    isEditing: Bool,
    typed: Bool,
    atOnce: Bool,
    startExpanded: Bool,
    editing: MutableState<Bool>,
    textRequester: FocusRequester,
    editRequester: FocusRequester,
) {
    let keyboard = LocalSoftwareKeyboardController.current

    LaunchedEffect(isExpanded) { _ in
        // A finger or a mouse starts typing at once; refused focus would leave the field waiting
        // for a second tap.
        guard isExpanded else { return }
        if atOnce || (typed && !startExpanded) {
            editing.value = true
        } else {
            _ = await textRequester.requestWhenReady()
        }
    }
    LaunchedEffect(isEditing) { _ in
        guard isEditing else { return }
        _ = await editRequester.requestWhenReady()
        _ = try? await withFrameNanos { _ in }
        keyboard?.show()
    }
}

/// The soft red bloom around the field while it listens.
@Composable
private func SearchGlow(
    glowIn: MutableState<Float>,
    pulse: InfiniteTransitionAnimationState<Float>?,
) {
    Box(
        Modifier.empty.matchParentSize()
            .drawBehind { draw in
                let radius = draw.size.height / 2
                // Stacked translucent rounded rects, each a little larger and fainter: a cheap
                // glow.
                let pulseNow = pulse?.value ?? 1
                let spread = glowSpread * CGFloat(pulseNow)
                let alpha = glowAlpha * glowIn.value * pulseNow
                for layer in stride(from: glowLayers, through: 1, by: -1) {
                    let grow = CGFloat(layer) * spread
                    draw.drawRoundRect(
                        voiceRed.copy(alpha: alpha),
                        topLeft: CGPoint(x: -grow, y: -grow),
                        size: CGSize(
                            width: draw.size.width + grow * 2,
                            height: draw.size.height + grow * 2,
                        ),
                        cornerRadius: radius + grow,
                    )
                }
            }
    ) {}
}

/// Size worked out while measuring: closed is a circle as wide as it is tall, open is
/// `expandedWidth` (or all the width it's given). The animation skips composition.
private func searchSized(open: MutableState<Float>, expandedWidth: CGFloat?, height: CGFloat?)
    -> Modifier
{
    Modifier.empty
        .layout { child, constraints in
            let fieldHeight =
                height.map { min(max($0, constraints.minH), constraints.maxH) }
                ?? (constraints.maxH.isFinite ? constraints.maxH : searchDefaultHeight)
            let full =
                expandedWidth ?? (constraints.maxW.isFinite ? constraints.maxW : searchDefaultWidth)
            let wanted = fieldHeight + (full - fieldHeight) * CGFloat(open.value)
            let fieldWidth = min(max(wanted.rounded(), constraints.minW), constraints.maxW)
            let placeable = child.measure(
                Constraints(
                    minW: fieldWidth,
                    maxW: fieldWidth,
                    minH: fieldHeight,
                    maxH: fieldHeight,
                )
            )
            return SwiftMultiplatform.layout(fieldWidth, fieldHeight) { _ in
                placeable.place(x: 0, y: 0)
            }
        }
}

/// Collapses the field when focus leaves the whole control while its text is empty.
private func searchFocusChanged(
    _ hasFocus: Bool,
    groupHasFocus: MutableState<Bool>,
    hadFocus: MutableState<Bool>,
    expanded: MutableState<Bool>,
    scope: TaskScope,
    query: String,
    onClose: @escaping () -> Void,
) {
    groupHasFocus.value = hasFocus
    if hasFocus {
        hadFocus.value = true
    } else if hadFocus.value && expanded.value {
        // Moving between the mic and the field passes through a brief "no focus" state. Wait a
        // frame and only collapse if focus really left the control.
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

extension Modifier {
    /// The closed button: shows the focus, and a click opens the field.
    fileprivate __consuming func openingOnClick(
        source: MutableInteractionSource,
        lit: Bool,
        expanded: MutableState<Bool>,
    ) -> Modifier {
        drawBehind { draw in
            if lit && !expanded.value { draw.drawRect(Color(1, 1, 1, 0.3)) }
        }
        .clickable(
            interactionSource: source,
            indication: pressIndication(),
            enabled: !expanded.value,
        ) { expanded.value = true }
    }

    /// The listening edge: drawn (not a border modifier) so the pulse is read while drawing only.
    fileprivate __consuming func withListeningEdge(
        glowIn: MutableState<Float>,
        pulse: InfiniteTransitionAnimationState<Float>?,
    ) -> Modifier {
        drawWithContent { draw in
            draw.drawContent()
            let alpha = glowIn.value * (pulse?.value ?? 1)
            if alpha > 0 {
                draw.drawRoundRect(
                    voiceRed.copy(alpha: alpha),
                    topLeft: CGPoint(x: listeningEdge / 2, y: listeningEdge / 2),
                    size: CGSize(
                        width: draw.size.width - listeningEdge,
                        height: draw.size.height - listeningEdge,
                    ),
                    cornerRadius: draw.size.height / 2,
                    style: .stroke(width: listeningEdge),
                )
            }
        }
    }
}

/// The mic, the search icon and the text, in a row.
@Composable
private func SearchRow(
    _ sized: Modifier,
    field: TextFieldValue,
    edited: MutableState<TextFieldValue>,
    query: String,
    editing: MutableState<Bool>,
    typed: Bool,
    isExpanded: Bool,
    listening: Bool,
    pulse: InfiniteTransitionAnimationState<Float>?,
    showsMic: Bool,
    textRequester: FocusRequester,
    micRequester: FocusRequester,
    editRequester: FocusRequester,
    onVoiceClick: @escaping () -> Void,
    onQueryChange: @escaping (String) -> Void,
    onSubmit: @escaping (String) -> Void,
) {
    Row(sized, verticalAlignment: .center) {
        // Voice sits on the left, before the search icon and the text.
        AnimatedVisibility(
            isExpanded,
            enter: expandHorizontally(animationSpec: .tween(durationMillis: openMillis))
                + fadeIn(animationSpec: .tween(durationMillis: 200)),
            exit: shrinkHorizontally(animationSpec: .tween(durationMillis: 200))
                + fadeOut(animationSpec: .tween(durationMillis: 120)),
        ) { _ in
            // Left out where there is no speech recogniser to press it for.
            if showsMic {
                SearchMic(
                    listening: listening,
                    pulse: pulse,
                    requester: micRequester,
                    onClick: onVoiceClick,
                )
            }
        }
        SearchIcon(modifier: Modifier.empty.padding(start: 4))
        AnimatedVisibility(
            isExpanded,
            enter: expandHorizontally(animationSpec: .tween(durationMillis: openMillis))
                + fadeIn(animationSpec: .tween(durationMillis: 200)),
            exit: shrinkHorizontally(animationSpec: .tween(durationMillis: 200))
                + fadeOut(animationSpec: .tween(durationMillis: 120)),
        ) { _ in
            SearchText(
                field: field,
                edited: edited,
                query: query,
                editing: editing,
                typed: typed,
                textRequester: textRequester,
                editRequester: editRequester,
                micRequester: showsMic ? micRequester : nil,
                onQueryChange: onQueryChange,
                onSubmit: onSubmit,
            )
        }
    }
}
