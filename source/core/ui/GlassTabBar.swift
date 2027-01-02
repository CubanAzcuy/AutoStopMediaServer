import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let capsule = Shape.rounded(31)
private let barHeight: CGFloat = 62
/// Between the bar and the sides of the window.
private let barSideGap: CGFloat = 18
/// Between the bar and the system's navigation inset, and the least between the bar and the
/// window's bottom.
private let barInsetGap: CGFloat = 8
private let barBottomGap: CGFloat = 12
/// Between the bar at rest and the last of the content.
private let barAir: CGFloat = 8
/// Between the bar's edge and the pill.
private let pillInset: CGFloat = 4

/// The room content has to leave at its bottom for a `GlassTabBar` drawn over it: the bar, the gap
/// under it, the system's navigation bar and a little air.
@Composable
public func glassTabBarHeight() -> CGFloat {
    platformTabBarHeight() ?? ownTabBarHeight()
}

@Composable
private func ownTabBarHeight() -> CGFloat {
    barHeight + barBottom() + barAir
}

/// From the window's bottom to the bar's.
@Composable
private func barBottom() -> CGFloat {
    max(WindowInsets.navigationBars.asPaddingValues().bottom + barInsetGap, barBottomGap)
}

/// The phone style's bottom bar (`LocalLayoutStyle`): the platform's own (`PlatformTabBar`), else
/// `OwnTabBar`.
/// composelint:ignore ModifierNotUsedAtRoot, ModifierReused - one is drawn
@Composable
public func GlassTabBar(
    _ tabs: [TabItem],
    hazeState: HazeState,
    onClick: @escaping (TabItem) -> Void,
    modifier: Modifier = .empty,
) {
    PlatformTabBar(tabs, onClick: onClick, modifier: modifier) {
        OwnTabBar(tabs, hazeState: hazeState, onClick: onClick, modifier: modifier)
    }
}

/// The app's bar: a glass capsule floating over the content, its tabs spread evenly, each an icon
/// over a short label, and one pill behind the selected one. The pill slides to the tab picked, and
/// a finger can take hold of it and drag it to another, as iOS 26's tab bar. Put it at the bottom
/// of a `Box`, over the content. Give it the background's `HazeState` and mark the content with
/// `glassSource(hazeState, zIndex: 1)`: both then show blurred through the bar.
@Composable
private func OwnTabBar(
    _ tabs: [TabItem],
    hazeState: HazeState,
    onClick: @escaping (TabItem) -> Void,
    modifier: Modifier = .empty,
) {
    let colors = LocalGlassColors.current
    let absorbing = remember { MutableInteractionSource() }
    let shadow = Color(0, 0, 0, 0.6)
    Box(modifier.fillMaxWidth().padding(start: barSideGap, end: barSideGap, bottom: barBottom())) {
        // The glass is beside the tabs, not around them: a lifted pill may stand out of the bar.
        Box(
            Modifier.empty.matchParentSize()
                .shadow(10, shape: capsule, clip: false, ambientColor: shadow, spotColor: shadow)
                .clip(capsule)
                .hourGlass(
                    hazeState,
                    shape: capsule,
                    tint: colors.tint(colors.isDark ? 0.2 : 0.46),
                    blurRadius: 24,
                    borderAlpha: 0.18,
                    solidBlur: true,
                )
                // Taps between the tabs stop here.
                .focusProperties { $0.canFocus = false }
                .clickable(interactionSource: absorbing, indication: nil, onClick: {})
        ) {}
        GlassPillRow(tabs, onClick: onClick)
    }
}

/// The tabs, with the one pill. The behaviour is the library's `GlassTabTray`'s, for tabs of equal
/// width with an icon over the label.
@Composable
private func GlassPillRow(_ tabs: [TabItem], onClick: @escaping (TabItem) -> Void) {
    let colors = LocalGlassColors.current
    let pill = rememberSlidingPill(
        selected: tabs.firstIndex { $0.selected } ?? 0,
        count: tabs.count,
        measured: false,
        onSelect: { index in if index < tabs.count { onClick(tabs[index]) } },
    )
    let look = SlidingPillLook(colors: colors, tint: 0.24, borderAlpha: 0.35, cornerRadius: nil)
    Row(
        Modifier.empty.fillMaxWidth().height(barHeight).padding(pillInset).selectableGroup()
            .slidingPill(pill, look: look),
        verticalAlignment: .center,
    ) {
        for (index, tab) in tabs.enumerated() {
            key(tab.key) {
                let lit =
                    pill.motion.under.value < 0 ? tab.selected : index == pill.motion.under.value
                GlassTab(
                    tab,
                    lit: lit,
                    modifier: Modifier.empty.weight(1),
                    onClick: { onClick(tab) },
                )
            }
        }
    }
}

@Composable
private func GlassTab(
    _ tab: TabItem,
    lit: Bool,
    modifier: Modifier = .empty,
    onClick: @escaping () -> Void,
) {
    let colors = LocalGlassColors.current
    let source = remember { MutableInteractionSource() }
    let focused = isLit(source)
    let ink = lit || focused ? colors.onGlass : colors.onGlass.copy(alpha: 0.65)
    let style = LocalAppTypography.current.labelSmall
    Column(
        modifier
            .fillMaxHeight()
            .testTag(tab.label)
            .clip(capsule)
            .background(
                focused && !tab.selected ? colors.tint(0.14) : Color(1, 1, 1, 0),
                shape: capsule,
            )
            // No ripple: it would be a second pill beside the one that answers, by lifting or by
            // coming over.
            .selectable(
                selected: tab.selected,
                interactionSource: source,
                indication: nil,
                role: .tab,
                onClick: onClick,
            ),
        verticalArrangement: .center,
        horizontalAlignment: .center,
    ) {
        Glyph(tab.icon, size: 22, color: ink)
        BasicText(
            tab.label,
            modifier: Modifier.empty.padding(top: 3),
            style: style.copy(color: ink),
            overflow: .ellipsis,
            maxLines: 1,
        )
    }
}
