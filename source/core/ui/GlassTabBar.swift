import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let capsule = Shape.rounded(31)
private let barHeight: CGFloat = 62
/// Between the bar and the sides of the window.
private let barSideGap: CGFloat = 18
/// Between the bar and the system's navigation inset, and the least between the bar and the window's bottom.
private let barInsetGap: CGFloat = 8
private let barBottomGap: CGFloat = 12
/// Between the bar at rest and the last of the content.
private let barAir: CGFloat = 8
/// Between the bar's edge and the pill.
private let pillInset: CGFloat = 4
/// How long a pill let go on a tab waits for that tab to become the selected one.
private let refusalWait: UInt64 = 500_000_000

/// The room content has to leave at its bottom for a `GlassTabBar` drawn over it: the bar, the gap under it, the system's navigation bar and
/// a little air.
@Composable
public func glassTabBarHeight() -> CGFloat {
    barHeight + barBottom() + barAir
}

/// From the window's bottom to the bar's.
@Composable
private func barBottom() -> CGFloat {
    max(WindowInsets.navigationBars.asPaddingValues().bottom + barInsetGap, barBottomGap)
}

/// The phone style's bottom bar (`LocalLayoutStyle`): a glass capsule floating over the content, its tabs spread evenly, each an icon over a
/// short label, and one pill behind the selected one. The pill slides to the tab picked, and a finger can take hold of it and drag it to
/// another, as iOS 26's tab bar. Put it at the bottom of a `Box`, over the content. Give it the background's `HazeState` and mark the content
/// with `glassSource(hazeState, zIndex: 1)`: both then show blurred through the bar.
@Composable
public func GlassTabBar(_ tabs: [TabItem], hazeState: HazeState, onClick: @escaping (TabItem) -> Void, modifier: Modifier = .empty) {
    let colors = LocalGlassColors.current
    let absorbing = remember { MutableInteractionSource() }
    let shadow = Color(0, 0, 0, 0.6)
    Box(modifier.fillMaxWidth().padding(start: barSideGap, end: barSideGap, bottom: barBottom())) {
        // The glass is beside the tabs, not around them: a lifted pill may stand out of the bar.
        Box(Modifier.empty.matchParentSize()
            .shadow(10, shape: capsule, clip: false, ambientColor: shadow, spotColor: shadow)
            .clip(capsule)
            .hourGlass(hazeState, shape: capsule, tint: colors.tint(colors.isDark ? 0.2 : 0.46), blurRadius: 24, borderAlpha: 0.18,
                       solidBlur: true)
            // Taps between the tabs stop here.
            .focusProperties { $0.canFocus = false }
            .clickable(interactionSource: absorbing, indication: nil, onClick: {})) {}
        GlassPillRow(tabs, onClick: onClick)
    }
}

/// What the pill's gesture needs to know, as the screen last had it. Kept outside the composition: the finger reads it while moving.
private final class GlassPillPlaces {
    var selected = 0
    var count = 0
    var rightToLeft = false
    var onSelect: (Int) -> Void = { _ in }

    func slots(width: CGFloat) -> TabSlots { TabSlots(width: Double(width), count: count, rightToLeft: rightToLeft) }
}

/// The pill's motion: its place counted in tabs, how far it is lifted and how far stretched, all read while drawing only.
private struct GlassPillMotion {
    let at: Animatable<Float>
    /// While dragged `at` is the finger itself; `slip` is how far away the pill was when taken, and is made up once.
    let slip: Animatable<Float>
    let lift: Animatable<Float>
    let stretch: Animatable<Float>
    /// The tab under a dragged pill, and after it is let go until that tab is the selected one; -1 otherwise.
    let under: MutableState<Int>
    /// Counts the drags let go: a caller may refuse the tab the pill was let go on.
    let released: MutableState<Int>
}

// The springs of the Cupertino components: travel, follow the finger, lift and settle.
private let travelSpring = AnimationSpec.spring(dampingRatio: 0.85, stiffness: 247, visibilityThreshold: 0.002)
private let followSpring = AnimationSpec.spring(dampingRatio: 1, stiffness: 1300, visibilityThreshold: 0.002)
private let liftSpring = AnimationSpec.spring(dampingRatio: 0.72, stiffness: 480, visibilityThreshold: 0.001)
private let settleSpring = AnimationSpec.spring(dampingRatio: 0.88, stiffness: 420, visibilityThreshold: 0.001)

/// The tabs, with the one pill. The behaviour is the library's `GlassTabTray`'s, for tabs of equal width with an icon over the label.
@Composable
private func GlassPillRow(_ tabs: [TabItem], onClick: @escaping (TabItem) -> Void) {
    let colors = LocalGlassColors.current
    let haptics = LocalHapticFeedback.current
    let scope = rememberCoroutineScope()
    let places = remember { GlassPillPlaces() }
    let selected = tabs.firstIndex { $0.selected } ?? 0
    places.selected = selected
    places.count = tabs.count
    places.rightToLeft = LocalLayoutDirection.current == .rtl
    places.onSelect = { index in if index < tabs.count { onClick(tabs[index]) } }
    let motion = remember {
        GlassPillMotion(at: Animatable(Float(selected)), slip: Animatable(Float(0)), lift: Animatable(Float(0)),
                        stretch: Animatable(Float(0)), under: mutableStateOf(-1), released: mutableStateOf(0))
    }
    LaunchedEffect(selected) { _ in
        motion.under.value = -1
        _ = await motion.at.animateTo(Float(selected), animationSpec: travelSpring)
    }
    // A caller may refuse the tab the pill was let go on. It answers in its own time, so wait for that before going back.
    LaunchedEffect(motion.released.value) { _ in
        try? await Task.sleep(nanoseconds: refusalWait)
        if Task.isCancelled { return }
        motion.under.value = -1
        if motion.at.targetValue == Float(places.selected) { return }
        _ = await motion.at.animateTo(Float(places.selected), animationSpec: travelSpring)
    }
    Row(Modifier.empty.fillMaxWidth().height(barHeight).padding(pillInset).selectableGroup()
        .drawBehind { canvas in
            let slots = places.slots(width: canvas.size.width)
            let lift = CGFloat(motion.lift.value)
            let long = 1 + CGFloat(motion.stretch.value)
            let width = (CGFloat(slots.slotWidth) + 12 * lift) * long
            let height = (canvas.size.height + 8 * lift) / long
            let centre = CGFloat(slots.pillStart(at: Double(motion.at.value + motion.slip.value)) + slots.slotWidth / 2)
            let origin = CGPoint(x: centre - width / 2, y: (canvas.size.height - height) / 2)
            canvas.drawRoundRect(colors.tint(0.24 + 0.08 * Float(max(0, lift))), topLeft: origin,
                                 size: CGSize(width: width, height: height), cornerRadius: height / 2)
            canvas.drawRoundRect(Color(1, 1, 1, 0.35), topLeft: CGPoint(x: origin.x + 0.5, y: origin.y + 0.5),
                                 size: CGSize(width: width - 1, height: height - 1), cornerRadius: height / 2, style: .stroke(width: 1))
        }
        .pointerInput("glass-pill") { input in
            // The bar is in no scroll container: a drag along it is the pill's.
            input.claimGestures(.horizontal)
            try await input.awaitEachGesture { gesture in
                try await followPill(input: input, gesture: gesture, places: places, motion: motion, scope: scope, haptics: haptics)
            }
        }, verticalAlignment: .center) {
        for (index, tab) in tabs.enumerated() {
            key(tab.key) {
                let lit = motion.under.value < 0 ? tab.selected : index == motion.under.value
                GlassTab(tab, lit: lit, modifier: Modifier.empty.weight(1), onClick: { onClick(tab) })
            }
        }
    }
}

/// Pointer handlers run on the main thread already (see `PointerInputActor`), so what the main actor owns is touched at once, in the same
/// frame as the touch; an `await` would hop and lose that.
private func onMainActor<T: Sendable>(_ body: @MainActor () -> T) -> T {
    MainActor.assumeIsolated(body)
}

/// One finger on the bar, from down to up. On the pill it lifts it; moving sideways takes the pill along, with a tick at each tab, and letting
/// go picks the tab it is on. A tap is left to the tab.
@PointerInputActor
private func followPill(input: PointerInputScope, gesture: AwaitPointerEventScope, places: GlassPillPlaces, motion: GlassPillMotion,
                        scope: TaskScope, haptics: any HapticFeedback) async throws {
    let first = try await gesture.awaitFirstDown(requireUnconsumed: false)
    if places.slots(width: input.size.width).contains(Double(first.position.x), tab: places.selected) {
        onMainActor { liftPill(motion, scope: scope) }
    }
    var moved = false
    var last = first
    while true {
        let event = try await gesture.awaitPointerEvent()
        guard let change = event.changes.first(where: { $0.id == first.id }) else { break }
        if !change.pressed {
            if moved && !change.isConsumed {
                change.consume()
                let index = onMainActor { dropPill(motion, scope: scope) }
                if index != places.selected { places.onSelect(index) }
            }
            break
        }
        if !moved {
            if change.isConsumed { break }
            let across = abs(change.position.x - first.position.x)
            let down = abs(change.position.y - first.position.y)
            let slop = input.viewConfiguration.touchSlop
            if down >= slop && down > across { break }
            guard across >= slop && across >= down else { continue }
            moved = true
            let taken = places.slots(width: input.size.width).position(of: Double(change.position.x))
            let selected = places.selected
            onMainActor { takePill(motion, from: selected, to: Float(taken), scope: scope) }
        }
        change.consume()
        let time = CGFloat(change.uptimeMillis - last.uptimeMillis) / 1000
        let speed = time > 0 ? abs(change.position.x - last.position.x) / time : 0
        last = change
        let slots = places.slots(width: input.size.width)
        let position = slots.position(of: Double(change.position.x))
        let index = slots.tab(at: position)
        onMainActor {
            movePill(motion, to: Float(position), stretch: Float(0.15 * tanh(0.0002 * speed / 0.15)), scope: scope)
            if index != motion.under.value {
                motion.under.value = index
                haptics.performHapticFeedback(.segmentTick)
            }
        }
    }
    let selected = places.selected
    onMainActor { restPill(motion, selected: Float(selected), dragged: moved, scope: scope) }
}

@MainActor
private func liftPill(_ motion: GlassPillMotion, scope: TaskScope) {
    _ = scope.launch { _ = await motion.lift.animateTo(1, animationSpec: liftSpring) }
}

@MainActor
private func takePill(_ motion: GlassPillMotion, from selected: Int, to position: Float, scope: TaskScope) {
    motion.under.value = selected
    motion.slip.snapTo(motion.at.value - position)
    _ = scope.launch { _ = await motion.slip.animateTo(0, animationSpec: followSpring) }
    liftPill(motion, scope: scope)
}

@MainActor
private func movePill(_ motion: GlassPillMotion, to position: Float, stretch: Float, scope: TaskScope) {
    motion.at.snapTo(position)
    // The next move takes over; a finger at rest lets it spring back.
    _ = scope.launch {
        _ = await motion.stretch.animateTo(stretch, animationSpec: followSpring)
        _ = await motion.stretch.animateTo(0, animationSpec: settleSpring)
    }
}

/// Let go after a drag: the pill settles on the tab under it, which is returned.
@MainActor
private func dropPill(_ motion: GlassPillMotion, scope: TaskScope) -> Int {
    let index = motion.under.value
    motion.at.snapTo(motion.at.value + motion.slip.value)
    motion.slip.snapTo(0)
    _ = scope.launch { _ = await motion.at.animateTo(Float(index), animationSpec: travelSpring) }
    return index
}

/// The gesture is over, however it ended.
@MainActor
private func restPill(_ motion: GlassPillMotion, selected: Float, dragged: Bool, scope: TaskScope) {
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

@Composable
private func GlassTab(_ tab: TabItem, lit: Bool, modifier: Modifier, onClick: @escaping () -> Void) {
    let colors = LocalGlassColors.current
    let source = remember { MutableInteractionSource() }
    let focused = isLit(source)
    let ink = lit || focused ? colors.onGlass : colors.onGlass.copy(alpha: 0.65)
    let style = LocalAppTypography.current.labelSmall
    Column(modifier
        .fillMaxHeight()
        .testTag(tab.label)
        .clip(capsule)
        .background(focused && !tab.selected ? colors.tint(0.14) : Color(1, 1, 1, 0), in: capsule)
        // No ripple: it would be a second pill beside the one that answers, by lifting or by coming over.
        .selectable(selected: tab.selected, interactionSource: source, indication: nil, role: .tab, onClick: onClick),
           verticalArrangement: .center, horizontalAlignment: .center) {
        Glyph(tab.icon, size: 22, color: ink)
        BasicText(tab.label, modifier: Modifier.empty.padding(top: 3), style: style.copy(color: ink), overflow: .ellipsis, maxLines: 1)
    }
}
