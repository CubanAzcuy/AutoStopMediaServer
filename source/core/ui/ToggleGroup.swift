import SwiftMultiplatform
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
/// The room the tray keeps at each side.
let traySideRoom: CGFloat = 16

/// A glass tray of tabs; one is selected. Focus moves along them without selecting. In a compact window the tray fills the width and the tabs
/// share it; in a wider one too narrow for them they scroll.
/// `requestInitialFocus`: focus the selected tab as the group appears, for a group that's the first thing to focus. `solidBlur`: for a tray
/// that content scrolls under, so its text doesn't show through.
@Composable
public func ToggleGroup(_ toggles: [Toggle], hazeState: HazeState, onClick: @escaping (Toggle) -> Void, modifier: Modifier = .empty,
                        requestInitialFocus: Bool = false, solidBlur: Bool = false) {
    // One requester per tab, always attached: adding or removing one on selection moves the focus a tab along.
    let requesters = remember(toggles.count) { FocusRequester.createRefs(toggles.count) }
    let selectedIndex = max(toggles.firstIndex { $0.selected } ?? 0, 0)
    let groupFocused = remember { mutableStateOf(false) }
    // With a remote the tray sits slightly smaller while focus is elsewhere.
    let resting = LocalInputStyle.current == .remote && !groupFocused.value
    let scale = animateFloatState(resting ? 0.94 : 1, animationSpec: .tween(durationMillis: 220))
    let colors = LocalGlassColors.current
    let scroll = rememberScrollState()
    let compact = LocalWindowClass.current == .compact
    let tray = compact ? modifier.fillMaxWidth() : modifier

    LaunchedEffect(requestInitialFocus) { _ in
        if requestInitialFocus && !requesters.isEmpty { _ = await requesters[selectedIndex].requestWhenReady() }
    }

    let framed = tray
        .graphicsLayer {
            $0.scaleX = CGFloat(scale.value)
            $0.scaleY = CGFloat(scale.value)
        }
        // Clear at each side in the TV style, so a lifted end tab and the tray's shadow have room; a phone's tray fills its column.
        .padding(horizontal: compact ? 0 : traySideRoom, vertical: 4)
        .shadow(3, shape: trayShape, clip: false)
        .clip(trayShape)
        .hourGlass(hazeState, shape: trayShape, tint: colors.tint(colors.isDark ? 0.26 : 0.46), blurRadius: solidBlur ? 24 : 4, borderAlpha: 0.15, solidBlur: solidBlur)
        // Entering the tray from outside always lands on the selected tab.
        .focusProperties { properties in
            properties.onEnter = { _ in if selectedIndex < requesters.count { requesters[selectedIndex].requestFocus() } }
        }
        .focusGroup()
        .onFocusChanged { groupFocused.value = $0.hasFocus }
    // Tabs that share the width need a width to share, which a scrolling row doesn't give.
    Row((compact ? framed : framed.horizontalScroll(scroll))
        .padding(horizontal: 1, vertical: 4), horizontalArrangement: .spacedBy(compact ? 2 : 12), verticalAlignment: .center) {
        for (index, toggle) in toggles.enumerated() {
            key(toggle.key) {
                if index < requesters.count {
                    ToggleItem(toggle, hazeState: hazeState, focusRequester: requesters[index], modifier: compact ? Modifier.empty.weight(1) : .empty,
                               sidePadding: compact ? 8 : 22, onClick: { onClick(toggle) })
                }
            }
        }
    }
}

@Composable
private func ToggleItem(_ toggle: Toggle, hazeState: HazeState, focusRequester: FocusRequester, modifier: Modifier, sidePadding: CGFloat,
                        onClick: @escaping () -> Void) {
    let colors = LocalGlassColors.current
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    let lift = animateFloatState(lit ? 1.03 : 1)
    let style = LocalAppTypography.current.labelLarge
    Box(modifier
        .padding(horizontal: 4)
        .graphicsLayer {
            $0.scaleX = CGFloat(lift.value)
            $0.scaleY = CGFloat(lift.value)
        }
        .testTag(toggle.label)
        .clip(GlassPillShape)
        .focusRequester(focusRequester)
        // The tab's only focus target.
        .selectable(selected: toggle.selected, interactionSource: source, indication: pressIndication(), role: .tab, onClick: onClick)
        .glassPill(hazeState, selected: toggle.selected, focused: lit)
        .padding(horizontal: sidePadding, vertical: 8), contentAlignment: .center) {
        BasicText(toggle.label,
                  style: style.copy(fontWeight: toggle.selected ? .Bold : style.fontWeight,
                                    color: toggle.selected || lit ? colors.onGlass : colors.onGlass.copy(alpha: 0.6)),
                  overflow: .ellipsis, maxLines: 1)
    }
}
