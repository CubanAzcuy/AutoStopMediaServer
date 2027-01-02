import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// One tab of a `ToggleGroup`. `key` also gives the order.
public struct Toggle: Equatable {
    public var label: String
    public var key: Int
    public var selected: Bool

    public init(label: String, key: Int, selected: Bool) {
        self.label = label
        self.key = key
        self.selected = selected
    }
}

private let trayShape = Shape.rounded(32)
/// The selected pill's corners, `GlassPillShape`'s.
private let toggleCorner: CGFloat = 14
/// The room the tray keeps at each side.
let traySideRoom: CGFloat = 16

/// One of a few tabs: the platform's segmented control (`PlatformSegmented`), else the app's glass
/// tray (`OwnToggleGroup`), which alone takes `solidBlur`. `inTray`: it stands where
/// the search field opens, and takes that much height.
@Composable
public func ToggleGroup(
    _ toggles: [Toggle],
    hazeState: HazeState,
    onClick: @escaping (Toggle) -> Void,
    modifier: Modifier = .empty,
    requestInitialFocus: Bool = false,
    solidBlur: Bool = false,
    inTray: Bool = false,
) {
    PlatformSegmented(
        toggles.map(\.label),
        selected: toggles.firstIndex(where: \.selected) ?? 0,
        onSelect: { onClick(toggles[$0]) },
        modifier: modifier,
        requestInitialFocus: requestInitialFocus,
        inTray: inTray,
    ) { placed in
        OwnToggleGroup(
            toggles,
            hazeState: hazeState,
            onClick: onClick,
            requestInitialFocus: requestInitialFocus,
            solidBlur: solidBlur,
            modifier: placed,
        )
    }
}

/// A glass tray of tabs; one is selected, with a pill behind it that slides to the tab picked and
/// can be dragged to another with a finger or a mouse (`slidingPill`). Focus moves along them
/// without selecting. In a compact window the tray fills the width and the tabs share it; in a
/// wider one too narrow for them they scroll. `requestInitialFocus`: focus the selected tab as the
/// group appears, for a group that's the first thing to focus. `solidBlur`: for a tray that content
/// scrolls under, so its text doesn't show through.
@Composable
private func OwnToggleGroup(
    _ toggles: [Toggle],
    hazeState: HazeState,
    onClick: @escaping (Toggle) -> Void,
    requestInitialFocus: Bool,
    solidBlur: Bool,
    modifier: Modifier = .empty,
) {
    // One requester per tab, always attached: adding or removing one on selection moves the focus a
    // tab along.
    let requesters = remember(toggles.count) { FocusRequester.createRefs(toggles.count) }
    let selectedIndex = max(toggles.firstIndex { $0.selected } ?? 0, 0)
    let groupFocused = remember { mutableStateOf(false) }
    let scale = trayScale(focused: groupFocused.value)
    let scroll = rememberScrollState()
    let compact = LocalWindowClass.current == .compact
    let pill = togglePill(
        toggles,
        selected: selectedIndex,
        scrolls: !compact && (scroll.canScrollForward || scroll.canScrollBackward),
        onClick: onClick,
    )
    FocusesSelected(requestInitialFocus, requesters: requesters, selected: selectedIndex)

    let framed = trayFocus(
        trayFrame(
            compact ? modifier.fillMaxWidth() : modifier,
            hazeState: hazeState,
            scale: scale,
            compact: compact,
            solidBlur: solidBlur,
        ),
        requesters: requesters,
        selected: selectedIndex,
        focused: groupFocused,
    )
    // Tabs that share the width need a width to share, which a scrolling row doesn't give.
    Row(
        (compact ? framed : framed.horizontalScroll(scroll))
            .padding(horizontal: 1, vertical: 4)
            .slidingPill(pill, look: toggleLook()),
        horizontalArrangement: .spacedBy(compact ? 2 : 12),
        verticalAlignment: .center,
    ) {
        ToggleItems(
            toggles,
            requesters: requesters,
            pill: pill,
            compact: compact,
            onClick: onClick,
        )
    }
}

@Composable
private func toggleLook() -> SlidingPillLook {
    SlidingPillLook(
        colors: LocalGlassColors.current,
        tint: 0.22,
        borderAlpha: 0.5,
        cornerRadius: toggleCorner,
    )
}

/// With a remote the tray sits slightly smaller while focus is elsewhere.
@Composable
private func trayScale(focused: Bool) -> () -> Float {
    let resting = LocalInputStyle.current == .remote && !focused
    let scale = animateFloatState(resting ? 0.94 : 1, animationSpec: .tween(durationMillis: 220))
    return { scale.value }
}

@Composable
private func togglePill(
    _ toggles: [Toggle],
    selected: Int,
    scrolls: Bool,
    onClick: @escaping (Toggle) -> Void,
) -> SlidingPill {
    let pill = rememberSlidingPill(
        selected: selected,
        count: toggles.count,
        measured: true,
        onSelect: { index in if index < toggles.count { onClick(toggles[index]) } },
    )
    pill.places.scrolls = scrolls
    return pill
}

@Composable
private func FocusesSelected(_ asked: Bool, requesters: [FocusRequester], selected: Int) {
    LaunchedEffect(asked) { _ in
        if asked && !requesters.isEmpty {
            _ = await requesters[selected].requestWhenReady()
        }
    }
}

/// Entering the tray from outside always lands on the selected tab.
private func trayFocus(
    _ tray: Modifier,
    requesters: [FocusRequester],
    selected: Int,
    focused: MutableState<Bool>,
) -> Modifier {
    tray
        .focusProperties { properties in
            properties.onEnter = { _ in
                if selected < requesters.count { requesters[selected].requestFocus() }
            }
        }
        .focusGroup()
        .onFocusChanged { focused.value = $0.hasFocus }
}

/// The tray's glass, a little smaller while `scale` says so.
@Composable
private func trayFrame(
    _ trayModifier: Modifier,
    hazeState: HazeState,
    scale: @escaping () -> Float,
    compact: Bool,
    solidBlur: Bool,
) -> Modifier {
    let colors = LocalGlassColors.current
    let value =
        trayModifier
        .graphicsLayer {
            $0.scaleX = CGFloat(scale())
            $0.scaleY = CGFloat(scale())
        }
        // Clear at each side in the TV style, so a lifted end tab and the tray's shadow have room;
        // a phone's tray fills its column.
        .padding(horizontal: compact ? 0 : traySideRoom, vertical: 4)
        .shadow(3, shape: trayShape, clip: false)
        .clip(trayShape)
        .hourGlass(
            hazeState,
            shape: trayShape,
            tint: colors.tint(colors.isDark ? 0.26 : 0.46),
            blurRadius: solidBlur ? 24 : 4,
            borderAlpha: 0.15,
            solidBlur: solidBlur,
        )
    return value
}

/// The tabs in the row, the one under the dragged pill lit.
@Composable
private func ToggleItems(
    _ toggles: [Toggle],
    requesters: [FocusRequester],
    pill: SlidingPill,
    compact: Bool,
    onClick: @escaping (Toggle) -> Void,
) {
    for (index, toggle) in toggles.enumerated() {
        key(toggle.key) {
            if index < requesters.count {
                let lit =
                    pill.motion.under.value < 0
                    ? toggle.selected : index == pill.motion.under.value
                ToggleItem(
                    toggle,
                    index: index,
                    places: pill.places,
                    lit: lit,
                    focusRequester: requesters[index],
                    sidePadding: compact ? 8 : 22,
                    modifier: compact ? Modifier.empty.weight(1) : .empty,
                    onClick: { onClick(toggle) },
                )
            }
        }
    }
}

/// One tab's label and focus target. `lit`: selected, or under the dragged pill.
@Composable
private func ToggleItem(
    _ toggle: Toggle,
    index: Int,
    places: SlidingPillPlaces,
    lit: Bool,
    focusRequester: FocusRequester,
    sidePadding: CGFloat,
    modifier: Modifier = .empty,
    onClick: @escaping () -> Void,
) {
    let colors = LocalGlassColors.current
    let source = remember { MutableInteractionSource() }
    let focused = isLit(source)
    let lift = animateFloatState(focused ? 1.03 : 1)
    places.swells[index] = lift
    let style = LocalAppTypography.current.labelLarge
    // The selected tab's look is the pill behind it; another's is this fainter fill while focused.
    let fill =
        focused && !toggle.selected ? colors.tint(colors.isDark ? 0.12 : 0.14) : Color(1, 1, 1, 0)
    Box(
        modifier
            .padding(horizontal: 4)
            .onPlaced { places.place(index, $0) }
            .graphicsLayer {
                $0.scaleX = CGFloat(lift.value)
                $0.scaleY = CGFloat(lift.value)
            }
            .testTag(toggle.label)
            .clip(GlassPillShape)
            .focusRequester(focusRequester)
            // The tab's only focus target.
            .selectable(
                selected: toggle.selected,
                interactionSource: source,
                indication: pressIndication(),
                role: .tab,
                onClick: onClick,
            )
            .background(fill, shape: GlassPillShape)
            .padding(horizontal: sidePadding, vertical: 8),
        contentAlignment: .center,
    ) {
        BasicText(
            toggle.label,
            style: style.copy(
                fontWeight: toggle.selected ? .Bold : style.fontWeight,
                color: lit || focused ? colors.onGlass : colors.onGlass.copy(alpha: 0.6),
            ),
            overflow: .ellipsis,
            maxLines: 1,
        )
    }
}
