import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// How the search field opens, closes, sizes itself and follows the focus.

/// Opening the field gives it the focus, or starts typing at once; typing shows the keyboard.
@Composable
func SearchTypingEffects(
    _ state: SearchFieldState,
    isExpanded: Bool,
    isEditing: Bool,
    typed: Bool,
    atOnce: Bool,
    startExpanded: Bool,
) {
    let keyboard = LocalSoftwareKeyboardController.current

    LaunchedEffect(isExpanded) { _ in
        // A finger or a mouse starts typing at once; refused focus would leave the field waiting
        // for a second tap.
        guard isExpanded else { return }
        if atOnce || (typed && !startExpanded) {
            state.editing.value = true
        } else {
            _ = await state.textRequester.requestWhenReady()
        }
    }
    LaunchedEffect(isEditing) { _ in
        guard isEditing else { return }
        _ = await state.editRequester.requestWhenReady()
        _ = try? await withFrameNanos { _ in }
        keyboard?.show()
    }
}

/// The field's size, from a circle (closed) to open. Read only while measuring, so opening and
/// closing doesn't recompose.
@Composable
func searchSize(_ state: SearchFieldState, expandedWidth: CGFloat?, height: CGFloat?)
    -> Modifier
{
    let open = animateFloatState(
        state.expanded.value ? 1 : 0,
        animationSpec: .tween(durationMillis: openMillis),
    )
    return searchSized(open: open, expandedWidth: expandedWidth, height: height)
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
func searchFocusChanged(
    _ hasFocus: Bool,
    _ state: SearchFieldState,
    scope: TaskScope,
    query: String,
    onClose: @escaping () -> Void,
) {
    state.groupHasFocus.value = hasFocus
    if hasFocus {
        state.hadFocus.value = true
    } else if state.hadFocus.value && state.expanded.value {
        // Moving between the mic and the field passes through a brief "no focus" state. Wait a
        // frame and only collapse if focus really left the control.
        scope.launch {
            _ = try? await withFrameNanos { _ in }
            if !state.groupHasFocus.value && state.expanded.value && query.isEmpty {
                state.hadFocus.value = false
                state.expanded.value = false
                onClose()
            }
        }
    }
}

extension Modifier {
    /// The closed button: shows the focus, and a click opens the field.
    __consuming func openingOnClick(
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
}

// The glow while the field listens.

/// The listening glow: its strength, whether it shows at all, and its breathing.
struct ListeningGlow {
    let strength: () -> Float
    let glowing: Bool
    let pulse: InfiniteTransitionAnimationState<Float>?
}

/// A soft red bloom that breathes around the field, fading in and out with `listening`. Strength
/// and pulse are read only while drawing, so the pulse never recomposes the field.
@Composable
func rememberListeningGlow(_ listening: Bool) -> ListeningGlow {
    let glowIn = animateFloatState(listening ? 1 : 0, animationSpec: .tween(durationMillis: 300))
    // Recomposes only when the glow starts or ends, not on every frame of its fade.
    let glowing = remember { derivedStateOf { glowIn.value > 0 } }.value
    // The pulse only exists while there's something to pulse: an infinite animation that's read
    // while drawing redraws the field every frame, however faint the glow.
    let pulse = listening || glowing ? rememberPulse() : nil
    return ListeningGlow(strength: { glowIn.value }, glowing: glowing, pulse: pulse)
}
