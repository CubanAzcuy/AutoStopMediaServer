import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// One section of the app, on the phone's `GlassTabBar` or the top `TabBar`. `key` also gives the
/// order.
public struct TabItem: Equatable, Sendable {
    public var key: Int
    public var label: String
    public var icon: CircleIcon
    public var selected: Bool

    public init(key: Int, label: String, icon: CircleIcon, selected: Bool) {
        self.key = key
        self.label = label
        self.icon = icon
        self.selected = selected
    }
}

/// The height of the top `TabBar` and the gap under it, without the status bar over it.
private let topBarHeight =
    TopAppBarDefaults.topPadding + TopAppBarDefaults.height + TopAppBarDefaults.contentGap

/// The room content has to leave at its top for a `TabBar` drawn over it: the bar and the status
/// bar.
@Composable
public func tabBarHeight() -> CGFloat {
    topBarHeight + WindowInsets.statusBars.asPaddingValues().top
}

/// The bar at the top of a screen in the TV style (`LocalLayoutStyle`: a TV or a wide window): the
/// glass tray of tabs in the middle, and `end` (an avatar, a gear) at the end, `start` (a back
/// button) at the start. `requestInitialFocus`: focus the selected tab as the bar appears.
@Composable
public func TabBar(
    _ tabs: [TabItem],
    hazeState: HazeState,
    onClick: @escaping (TabItem) -> Void,
    modifier: Modifier = .empty,
    requestInitialFocus: Bool = false,
    start: (() -> Void)? = nil,
    end: (() -> Void)? = nil,
) {
    CenterAlignedTopAppBar(
        modifier: modifier,
        center: {
            ToggleGroup(
                tabs.map { Toggle(label: $0.label, key: $0.key, selected: $0.selected) },
                hazeState: hazeState,
                onClick: { toggle in
                    if let tab = tabs.first(where: { $0.key == toggle.key }) { onClick(tab) }
                },
                requestInitialFocus: requestInitialFocus,
                solidBlur: true,
            )
        },
        navigationIcon: { start?() },
        actions: { end?() },
    )
}
