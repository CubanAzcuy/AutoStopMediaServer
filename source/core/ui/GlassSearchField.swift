import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// The app's own search field. The library has a `GlassSearchField` too; this one has the mic, the
// listening glow and the app's focus rules.

public let searchDefaultWidth: CGFloat = 480
public let searchDefaultHeight: CGFloat = 40
let voiceRed = Color(0xFFFF_3B47)
let openMillis = 260

/// A glass search control. Collapsed it is a search icon. Pressed, it widens into a text field with
/// a mic button on its left. Focus leaving the whole control while the text is empty collapses it.
///
/// D-pad: Left at the start of the text moves to the mic; Right from the mic returns to the text.
///
/// `startExpanded`: starts open, for when search is shown in place of the tray. `onClose`: the
/// field collapsed (focus left while empty). `listening`: voice input is on, so the field glows red
/// and the mic pulses. `expandedWidth`: width when open; nil fills the width it's given (the tray
/// uses this to match its own size). `height`: open or closed; nil fills the height it's given.
@Composable  // composelint:ignore ModifierNotUsedAtRoot, ModifierReused - one is drawn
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
            onVoiceClick: onVoiceClick,
            onSubmit: onSubmit,
            startExpanded: startExpanded,
            onClose: onClose,
            listening: listening,
            expandedWidth: expandedWidth,
            height: height,
            showsMic: showsMic,
            modifier: modifier,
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

/// What `OwnSearchField` keeps between compositions.
final class SearchFieldState {
    let expanded: MutableState<Bool>
    // Collapse only after the control has had focus and then lost it, not on the swap-in.
    let hadFocus = mutableStateOf(false)
    let groupHasFocus = mutableStateOf(false)
    // On a TV the on-screen keyboard takes over the D-pad while it is up. So opening search focuses
    // the field without typing; OK on the field starts typing (and shows the keyboard). Left
    // reaches the mic.
    let editing = mutableStateOf(false)
    // Text plus cursor, so Left can tell when the cursor is at the start. Outside changes (voice)
    // replace what's shown without writing state during composition: typing writes `edited`.
    let edited: MutableState<TextFieldValue>
    let textRequester = FocusRequester()
    let micRequester = FocusRequester()
    let editRequester = FocusRequester()

    init(startExpanded: Bool, query: String) {
        expanded = mutableStateOf(startExpanded)
        edited = mutableStateOf(
            TextFieldValue(text: query, selection: TextRange(query.utf16.count))
        )
    }

    /// What the field shows: what was typed, or `query` with the cursor at its end when it changed
    /// from outside.
    func shown(_ query: String) -> TextFieldValue {
        edited.value.text == query
            ? edited.value
            : TextFieldValue(text: query, selection: TextRange(query.utf16.count))
    }
}

/// The app's own field.
@Composable
private func OwnSearchField(
    hazeState: HazeState,
    query: String,
    onQueryChange: @escaping (String) -> Void,
    onVoiceClick: @escaping () -> Void,
    onSubmit: @escaping (String) -> Void,
    startExpanded: Bool,
    onClose: @escaping () -> Void,
    listening: Bool,
    expandedWidth: CGFloat?,
    height: CGFloat?,
    showsMic: Bool,
    modifier: Modifier = .empty,
) {
    let state = remember { SearchFieldState(startExpanded: startExpanded, query: query) }
    let (typed, atOnce) = howTypingStarts()
    let field = state.shown(query)
    let isExpanded = state.expanded.value
    SearchTypingEffects(
        state,
        isExpanded: isExpanded,
        isEditing: state.editing.value,
        typed: typed,
        atOnce: atOnce,
        startExpanded: startExpanded,
    )
    let glow = rememberListeningGlow(listening)
    let size = searchSize(state, expandedWidth: expandedWidth, height: height)
    let shell = searchShell(
        size,
        state,
        glow: glow,
        hazeState: hazeState,
        query: query,
        onClose: onClose,
    )

    Box(modifier) {
        if glow.glowing { SearchGlow(strength: glow.strength, pulse: glow.pulse) }
        SearchRow(
            shell,
            state,
            field: field,
            query: query,
            typed: typed,
            isExpanded: isExpanded,
            listening: listening,
            pulse: glow.pulse,
            showsMic: showsMic,
            onVoiceClick: onVoiceClick,
            onQueryChange: onQueryChange,
            onSubmit: onSubmit,
        )
    }
}

/// The field's glass, its edge while listening, and the closed button's focus and click.
@Composable
private func searchShell(
    _ sizeModifier: Modifier,
    _ state: SearchFieldState,
    glow: ListeningGlow,
    hazeState: HazeState,
    query: String,
    onClose: @escaping () -> Void,
) -> Modifier {
    let scope = rememberCoroutineScope()
    let colors = LocalGlassColors.current
    // The closed button shows it has the focus: filled as the mic is.
    let closedSource = remember { MutableInteractionSource() }
    let closedLit = isLit(closedSource)
    // Fully round ends at any height.
    let shape = Shape.circle
    let value =
        sizeModifier
        .clip(shape)
        .hourGlass(
            hazeState,
            shape: shape,
            tint: colors.tint(colors.isDark ? 0.2 : 0.3),
            blurRadius: 6,
            borderAlpha: 0.3,
        )
        .withListeningEdge(strength: glow.strength, pulse: glow.pulse)
        .focusGroup()
        // Collapse when focus leaves the whole control (moving between mic and text does not
        // count).
        .onFocusChanged {
            searchFocusChanged($0.hasFocus, state, scope: scope, query: query, onClose: onClose)
        }
        .openingOnClick(source: closedSource, lit: closedLit, expanded: state.expanded)
        .padding(horizontal: 6)
    return value
}

/// The mic, the search icon and the text, in a row.
@Composable
private func SearchRow(
    _ sizedModifier: Modifier,
    _ state: SearchFieldState,
    field: TextFieldValue,
    query: String,
    typed: Bool,
    isExpanded: Bool,
    listening: Bool,
    pulse: InfiniteTransitionAnimationState<Float>?,
    showsMic: Bool,
    onVoiceClick: @escaping () -> Void,
    onQueryChange: @escaping (String) -> Void,
    onSubmit: @escaping (String) -> Void,
) {
    Row(sizedModifier, verticalAlignment: .center) {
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
                    requester: state.micRequester,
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
                state,
                field: field,
                query: query,
                typed: typed,
                showsMic: showsMic,
                onQueryChange: onQueryChange,
                onSubmit: onSubmit,
            )
        }
    }
}
