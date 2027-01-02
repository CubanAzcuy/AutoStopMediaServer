import SwiftMultiplatformNavigation

/// The app's navigator, over the Navigation 3 back stack; each screen gets its own. Screens never
/// touch the back stack. A detail screen is always the last and the only one of its kind, so that a
/// wide window can show it beside the rest.
public final class BackStackNavigator: Navigator {
    private let backStack: NavBackStack
    private let screen: AnyNavKey
    private let hasTwoColumns: Bool
    private let isDetail: (AnyNavKey) -> Bool

    public init(
        _ backStack: NavBackStack,
        screen: AnyNavKey,
        hasTwoColumns: Bool,
        isDetail: @escaping (AnyNavKey) -> Bool,
    ) {
        self.backStack = backStack
        self.screen = screen
        self.hasTwoColumns = hasTwoColumns
        self.isDetail = isDetail
    }

    public func push(_ destination: any NavKey) {
        let destination = AnyNavKey(destination)
        let lists = backStack.keys.filter { !isDetail($0) }
        let details = backStack.keys.filter(isDetail)
        if isDetail(destination) {
            backStack.setKeys(lists + [destination])
        } else if lists.last != destination {
            // A screen that is already open further down comes to the top: a key can be in the
            // stack once only.
            backStack.setKeys(lists.filter { $0 != destination } + [destination] + details)
        }
    }

    public func showBeside(_ destination: any NavKey) { if hasTwoColumns { push(destination) } }
    public func goTo(_ root: any NavKey, above: [any NavKey]) {
        backStack.setKeys(([root] + above).map { AnyNavKey($0) })
    }
    /// Takes this screen away, also when the details of a movie are open beside it.
    public func back() {
        if screen != backStack.keys.first {
            backStack.setKeys(backStack.keys.filter { $0 != screen })
        }
    }
}
