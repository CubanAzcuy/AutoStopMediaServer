import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// One section of the app, on the phone's `GlassTabBar` or the top `TabBar`. `key` also gives the order.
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

/// The height of the top `TabBar`, without the status bar over it.
private let topBarHeight: CGFloat = 72

/// The room content has to leave at its top for a `TabBar` drawn over it: the bar and the status bar.
@Composable
public func tabBarHeight() -> CGFloat {
    topBarHeight + WindowInsets.statusBars.asPaddingValues().top
}

/// The bar at the top of a screen in the TV style (`LocalLayoutStyle`: a TV or a wide window): the glass tray of tabs in the middle, and `end` (an avatar, a gear) at the end.
/// `requestInitialFocus`: focus the selected tab as the bar appears.
@Composable
public func TabBar(_ tabs: [TabItem], hazeState: HazeState, onClick: @escaping (TabItem) -> Void, modifier: Modifier = .empty,
                   requestInitialFocus: Bool = false, end: (() -> Void)? = nil) {
    let side = screenSidePadding()
    Box(modifier.fillMaxWidth().windowInsetsPadding(.statusBars).height(topBarHeight), contentAlignment: .center) {
        ToggleGroup(tabs.map { Toggle(label: $0.label, key: $0.key, selected: $0.selected) }, hazeState: hazeState,
                    onClick: { toggle in
                        if let tab = tabs.first(where: { $0.key == toggle.key }) { onClick(tab) }
                    }, requestInitialFocus: requestInitialFocus, solidBlur: true)
        if let end {
            Box(Modifier.empty.align(.centerEnd).padding(end: side)) { end() }
        }
    }
}
