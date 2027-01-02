import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// The one pill behind a bar's selected tab, shared by `GlassTabBar` and `ToggleGroup`: it slides to
// the tab picked, and a finger or a mouse can take hold of it and drag it to another. The bar draws
// its tabs in a row and puts `slidingPill` at the end of the row's modifiers.

/// How long a pill let go on a tab waits for that tab to become the selected one.
private let refusalWait: UInt64 = 500_000_000

/// What the pill's gesture and drawing need to know, as the screen last had it. Kept outside the
/// composition: the finger reads it while moving.
final class SlidingPillPlaces {
    var selected = 0
    var count = 0
    var rightToLeft = false
    /// The bar is too narrow for its tabs and scrolls: only a drag that starts on the pill is the
    /// pill's.
    var scrolls = false
    var onSelect: (Int) -> Void = { _ in }
    /// The tabs' places as laid out, for tabs of their own widths; nil for tabs that share the
    /// bar's width equally.
    var measured: [Int: TabSlot]?
    /// How much each tab has grown, which its pill grows with.
    var swells: [Int: MutableState<Float>] = [:]
    /// Counts the changes of `measured`: the pill is drawn again when a tab moves.
    let moved = mutableStateOf(0)
    /// `moved`'s value, to count on without reading the state while laying out.
    private var moves = 0

    /// Nil until every tab has been placed.
    func slots(width: CGFloat) -> TabSlots? {
        guard let measured else {
            return TabSlots(width: Double(width), count: count, rightToLeft: rightToLeft)
        }
        let inOrder = (0..<count).compactMap { measured[$0] }
        // swiftlint:disable:next empty_count - a number, not a collection
        return count > 0 && inOrder.count == count
            ? TabSlots(inOrder, rightToLeft: rightToLeft) : nil
    }

    /// Tab `index` was laid out at `coordinates`, in the row.
    func place(_ index: Int, _ coordinates: LayoutCoordinates) {
        let slot = TabSlot(
            start: Double(coordinates.positionInParent.x),
            width: Double(coordinates.size.width),
        )
        if measured?[index] == slot { return }
        measured?[index] = slot
        moves += 1
        moved.value = moves
    }
}

/// The pill's motion: its place counted in tabs, how far it is lifted and how far stretched, all
/// read while drawing only.
struct SlidingPillMotion {
    let at: Animatable<Float>
    /// While dragged `at` is the finger itself; `slip` is how far away the pill was when taken, and
    /// is made up once.
    let slip: Animatable<Float>
    let lift: Animatable<Float>
    let stretch: Animatable<Float>
    /// The tab under a dragged pill, and after it is let go until that tab is the selected one; -1
    /// otherwise.
    let under: MutableState<Int>
    /// Counts the drags let go: a caller may refuse the tab the pill was let go on.
    let released: MutableState<Int>
}

/// One bar's pill, from `rememberSlidingPill`.
struct SlidingPill {
    let places: SlidingPillPlaces
    let motion: SlidingPillMotion
    let scope: TaskScope
    let haptics: any HapticFeedback
}

/// How a bar's pill is painted. `cornerRadius` nil: a capsule.
struct SlidingPillLook {
    let colors: GlassColors
    let tint: Float
    let borderAlpha: Float
    let cornerRadius: CGFloat?
}

// The springs of the Cupertino components: travel, follow the finger, lift and settle.
private let travelSpring = AnimationSpec.spring(
    dampingRatio: 0.85,
    stiffness: 247,
    visibilityThreshold: 0.002,
)
private let followSpring = AnimationSpec.spring(
    dampingRatio: 1,
    stiffness: 1300,
    visibilityThreshold: 0.002,
)
private let liftSpring = AnimationSpec.spring(
    dampingRatio: 0.72,
    stiffness: 480,
    visibilityThreshold: 0.001,
)
private let settleSpring = AnimationSpec.spring(
    dampingRatio: 0.88,
    stiffness: 420,
    visibilityThreshold: 0.001,
)

/// The pill of a bar of `count` tabs, on `selected`. `measured`: each tab says where it is
/// (`places.place`), else they share the width. `onSelect` is called with the tab a drag is let go
/// on.
@Composable
func rememberSlidingPill(
    selected: Int,
    count: Int,
    measured: Bool,
    onSelect: @escaping (Int) -> Void,
) -> SlidingPill {
    let haptics = LocalHapticFeedback.current
    let scope = rememberCoroutineScope()
    // One for as long as the bar is there: a tab that doesn't move isn't placed again.
    let places = remember {
        let places = SlidingPillPlaces()
        if measured { places.measured = [:] }
        return places
    }
    places.selected = selected
    places.count = count
    places.rightToLeft = LocalLayoutDirection.current == .rtl
    places.onSelect = onSelect
    let motion = remember {
        SlidingPillMotion(
            at: Animatable(Float(selected)),
            slip: Animatable(Float(0)),
            lift: Animatable(Float(0)),
            stretch: Animatable(Float(0)),
            under: mutableStateOf(-1),
            released: mutableStateOf(0),
        )
    }
    LaunchedEffect(selected) { _ in
        motion.under.value = -1
        _ = await motion.at.animateTo(Float(selected), animationSpec: travelSpring)
    }
    // A caller may refuse the tab the pill was let go on. It answers in its own time, so wait for
    // that before going back.
    LaunchedEffect(motion.released.value) { _ in
        try? await Task.sleep(nanoseconds: refusalWait)
        if Task.isCancelled { return }
        motion.under.value = -1
        if motion.at.targetValue == Float(places.selected) { return }
        _ = await motion.at.animateTo(Float(places.selected), animationSpec: travelSpring)
    }
    return SlidingPill(places: places, motion: motion, scope: scope, haptics: haptics)
}

extension Modifier {
    /// Draws the pill behind the row's tabs and takes the drags that move it. The chain is the same
    /// whatever the pill is doing.
    __consuming func slidingPill(_ pill: SlidingPill, look: SlidingPillLook) -> Modifier {
        drawBehind { canvas in drawPill(canvas, pill: pill, look: look) }
            .pointerInput(ObjectIdentifier(pill.places), pill.places.scrolls) { input in
                // A bar that doesn't scroll is in no sideways scroll container: a drag along it is
                // the pill's.
                if !pill.places.scrolls { input.claimGestures(.horizontal) }
                try await input.awaitEachGesture { gesture in
                    try await followPill(input: input, gesture: gesture, pill: pill)
                }
            }
    }
}

private func drawPill(_ canvas: DrawScope, pill: SlidingPill, look: SlidingPillLook) {
    _ = pill.places.moved.value
    guard let slots = pill.places.slots(width: canvas.size.width) else { return }
    let motion = pill.motion
    let position = Double(motion.at.value + motion.slip.value)
    let lift = CGFloat(motion.lift.value)
    let long = 1 + CGFloat(motion.stretch.value)
    let swell = CGFloat(pill.places.swells[slots.tab(at: position)]?.value ?? 1)
    let slotWidth = CGFloat(slots.width(at: position))
    let width = (slotWidth + 12 * lift) * long * swell
    let height = (canvas.size.height + 8 * lift) / long * swell
    let centre = CGFloat(slots.pillStart(at: position)) + slotWidth / 2
    let origin = CGPoint(x: centre - width / 2, y: (canvas.size.height - height) / 2)
    let radius = look.cornerRadius ?? height / 2
    canvas.drawRoundRect(
        look.colors.tint(look.tint + 0.08 * Float(max(0, lift))),
        topLeft: origin,
        size: CGSize(width: width, height: height),
        cornerRadius: radius,
    )
    canvas.drawRoundRect(
        Color(1, 1, 1, look.borderAlpha),
        topLeft: CGPoint(x: origin.x + 0.5, y: origin.y + 0.5),
        size: CGSize(width: width - 1, height: height - 1),
        cornerRadius: radius,
        style: .stroke(width: 1),
    )
}

/// Pointer handlers run on the main thread already (see `PointerInputActor`), so what the main
/// actor owns is touched at once, in the same frame as the touch; an `await` would hop and lose
/// that.
func onMainActor<T: Sendable>(_ body: @MainActor () -> T) -> T {
    MainActor.assumeIsolated(body)
}

/// One finger on the bar, from down to up. On the pill it lifts it; moving sideways takes the pill
/// along, with a tick at each tab, and letting go picks the tab it is on. A tap is left to the tab.
@PointerInputActor
private func followPill(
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
