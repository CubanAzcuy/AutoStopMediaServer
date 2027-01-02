import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// A finger on the sliding pill: pressing, dragging and letting go.

/// One finger on the bar, from down to up. On the pill it lifts it; moving sideways takes the pill
/// along, with a tick at each tab, and letting go picks the tab it is on. A tap is left to the tab.
@PointerInputActor
func followPill(
    input: PointerInputScope,
    gesture: AwaitPointerEventScope,
    pill: SlidingPill,
) async throws {
    let places = pill.places
    let motion = pill.motion
    let scope = pill.scope
    let first = try await gesture.awaitFirstDown(requireUnconsumed: false)
    let onPill =
        places.slots(width: input.size.width)?
        .contains(Double(first.position.x), tab: places.selected) ?? false
    // In a bar that scrolls, a drag beside the pill scrolls it.
    if places.scrolls && !onPill { return }
    if onPill {
        onMainActor { liftPill(motion, scope: scope) }
    }
    var moved = false
    var last = first
    while true {
        // Once it drags, the events are taken before the tab under the finger sees them, so its
        // press ends there.
        let event = try await gesture.awaitPointerEvent(moved ? .initial : .main)
        guard let change = event.changes.first(where: { $0.id == first.id }) else { break }
        if !change.pressed {
            if moved && !change.isConsumed { letGo(change, pill: pill) }
            break
        }
        if !moved {
            let start = dragStart(of: change, from: first, input: input, places: places)
            if start == .waits { continue }
            guard case .takes(let taken) = start else { break }
            moved = true
            let selected = places.selected
            onMainActor { takePill(motion, from: selected, to: Float(taken), scope: scope) }
        }
        change.consume()
        let previous = last
        last = change
        guard let slots = places.slots(width: input.size.width) else { break }
        drag(pill, to: change, after: previous, slots: slots)
    }
    let selected = places.selected
    onMainActor { restPill(motion, selected: Float(selected), dragged: moved, scope: scope) }
}

/// The pill is dropped where it is, and that tab is picked.
@PointerInputActor
private func letGo(_ change: PointerInputChange, pill: SlidingPill) {
    change.consume()
    let motion = pill.motion
    let scope = pill.scope
    let index = onMainActor { dropPill(motion, scope: scope) }
    if index != pill.places.selected { pill.places.onSelect(index) }
}

/// What a finger that hasn't dragged yet is doing.
private enum DragStart: Equatable {
    case waits, isNone
    /// It takes the pill along, from this far along the tabs.
    case takes(Double)
}

@PointerInputActor
private func dragStart(
    of change: PointerInputChange,
    from first: PointerInputChange,
    input: PointerInputScope,
    places: SlidingPillPlaces,
) -> DragStart {
    if change.isConsumed { return .isNone }
    let across = abs(change.position.x - first.position.x)
    let down = abs(change.position.y - first.position.y)
    let slop = input.viewConfiguration.touchSlop
    if down >= slop && down > across { return .isNone }
    guard across >= slop && across >= down else { return .waits }
    guard let slots = places.slots(width: input.size.width) else { return .isNone }
    return .takes(slots.position(of: Double(change.position.x)))
}

/// Takes the pill to the finger, stretched by its speed, with a tick at each tab.
@PointerInputActor
private func drag(
    _ pill: SlidingPill,
    to change: PointerInputChange,
    after last: PointerInputChange,
    slots: TabSlots,
) {
    let time = CGFloat(change.uptimeMillis - last.uptimeMillis) / 1000
    let speed = time > 0 ? abs(change.position.x - last.position.x) / time : 0
    let position = slots.position(of: Double(change.position.x))
    let index = slots.tab(at: position)
    let motion = pill.motion
    let scope = pill.scope
    let haptics = pill.haptics
    onMainActor {
        movePill(
            motion,
            to: Float(position),
            stretch: Float(0.15 * tanh(0.0002 * speed / 0.15)),
            scope: scope,
        )
        if index != motion.under.value {
            motion.under.value = index
            haptics.performHapticFeedback(.segmentTick)
        }
    }
}

@MainActor
private func liftPill(_ motion: SlidingPillMotion, scope: TaskScope) {
    _ = scope.launch { _ = await motion.lift.animateTo(1, animationSpec: liftSpring) }
}

@MainActor
private func takePill(
    _ motion: SlidingPillMotion,
    from selected: Int,
    to position: Float,
    scope: TaskScope,
) {
    motion.under.value = selected
    motion.slip.snapTo(motion.at.value - position)
    _ = scope.launch { _ = await motion.slip.animateTo(0, animationSpec: followSpring) }
    liftPill(motion, scope: scope)
}

@MainActor
private func movePill(
    _ motion: SlidingPillMotion,
    to position: Float,
    stretch: Float,
    scope: TaskScope,
) {
    motion.at.snapTo(position)
    // The next move takes over; a finger at rest lets it spring back.
    _ = scope.launch {
        _ = await motion.stretch.animateTo(stretch, animationSpec: followSpring)
        _ = await motion.stretch.animateTo(0, animationSpec: settleSpring)
    }
}

/// Let go after a drag: the pill settles on the tab under it, which is returned.
@MainActor
private func dropPill(_ motion: SlidingPillMotion, scope: TaskScope) -> Int {
    let index = motion.under.value
    motion.at.snapTo(motion.at.value + motion.slip.value)
    motion.slip.snapTo(0)
    _ = scope.launch { _ = await motion.at.animateTo(Float(index), animationSpec: travelSpring) }
    return index
}

/// The gesture is over, however it ended.
@MainActor
private func restPill(
    _ motion: SlidingPillMotion,
    selected: Float,
    dragged: Bool,
    scope: TaskScope,
) {
    if dragged {
        motion.released.value += 1
    }
    if motion.slip.value != 0 {
        motion.at.snapTo(motion.at.value + motion.slip.value)
        motion.slip.snapTo(0)
        _ = scope.launch { _ = await motion.at.animateTo(selected, animationSpec: travelSpring) }
    }
    _ = scope.launch { _ = await motion.lift.animateTo(0, animationSpec: settleSpring) }
}
