import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let barShape = Shape.rounded(topStart: 24, topEnd: 24)
private let pillShape = Shape.rounded(16)
private let barHeight: CGFloat = 64

/// The room content has to leave at its bottom for a `GlassTabBar` drawn over it: the bar and the system's navigation bar.
@Composable
public func glassTabBarHeight() -> CGFloat {
    barHeight + WindowInsets.navigationBars.asPaddingValues().bottom
}

/// The phone style's bottom bar (`LocalLayoutStyle`): tabs spread evenly across the width, each an icon over a short label, the selected one lit. Its glass reaches the
/// screen's bottom edge, under the system's navigation bar. Put it at the bottom of a `Box`, over the content. Give it the background's
/// `HazeState` and mark the content with `glassSource(hazeState, zIndex: 1)`: both then show blurred through the bar. (A state with only the
/// content in it would leave the sharp content showing where the content has gaps.)
@Composable
public func GlassTabBar(_ tabs: [TabItem], hazeState: HazeState, onClick: @escaping (TabItem) -> Void, modifier: Modifier = .empty) {
    let colors = LocalGlassColors.current
    Row(modifier
        .fillMaxWidth()
        .clip(barShape)
        .hourGlass(hazeState, shape: barShape, tint: colors.tint(colors.isDark ? 0.2 : 0.46), blurRadius: 24, borderAlpha: 0.15, solidBlur: true)
        .windowInsetsPadding(.navigationBars)
        .height(barHeight)
        .padding(horizontal: 4)
        .selectableGroup(), verticalAlignment: .center) {
        for tab in tabs {
            key(tab.key) {
                GlassTab(tab, modifier: Modifier.empty.weight(1), onClick: { onClick(tab) })
            }
        }
    }
}

@Composable
private func GlassTab(_ tab: TabItem, modifier: Modifier, onClick: @escaping () -> Void) {
    let colors = LocalGlassColors.current
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    let ink = tab.selected || lit ? colors.onGlass : colors.onGlass.copy(alpha: 0.6)
    let pill = tab.selected ? colors.tint(0.26) : lit ? colors.tint(0.14) : Color(1, 1, 1, 0)
    let style = LocalAppTypography.current.labelSmall
    Column(modifier
        .height(barHeight)
        .testTag(tab.label)
        .clip(pillShape)
        .selectable(selected: tab.selected, interactionSource: source, indication: pressIndication(), role: .tab, onClick: onClick),
           verticalArrangement: .center, horizontalAlignment: .center) {
        Box(Modifier.empty.size(56, 30).background(pill, in: pillShape), contentAlignment: .center) {
            Glyph(tab.icon, size: 22, color: ink)
        }
        BasicText(tab.label, modifier: Modifier.empty.padding(top: 4), style: style.copy(color: ink), overflow: .ellipsis, maxLines: 1)
    }
}
