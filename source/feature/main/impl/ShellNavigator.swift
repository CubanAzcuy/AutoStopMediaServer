import CoreNavigation
import FeatureMainApi
import SwiftMultiplatformNavigation

/// The navigator inside Main. Screens inside the shell (`inside`) go on the shell's own stack
/// (`inner`), under the one bar; a title that is opened goes to `onOpenTitle`; anything else
/// (Accounts, …) goes to the app's stack (`outer`), over or instead of Main. Presenters don't need
/// to know which is which.
///
/// Back pops the shell's stack until only its first screen is left, then leaves Main.
public final class ShellNavigator: Navigator {
    private let inner: NavBackStack
    private let outer: any Navigator
    private let onOpenTitle: (any NavKey) -> Void
    private let inside: (AnyNavKey) -> Bool

    public init(
        inner: NavBackStack,
        outer: any Navigator,
        onOpenTitle: @escaping (any NavKey) -> Void = { _ in },
        inside: @escaping (AnyNavKey) -> Bool = { MainTab(key: $0) != nil },
    ) {
        self.inner = inner
        self.outer = outer
        self.onOpenTitle = onOpenTitle
        self.inside = inside
    }

    public func push(_ destination: any NavKey) {
        if destination is TitleDetails || destination is TitlePlayer {
            onOpenTitle(destination)
        } else if inside(AnyNavKey(destination)) {
            inner.push(AnyNavKey(destination))
        } else {
            outer.push(destination)
        }
    }

    public func showBeside(_ destination: any NavKey) { outer.showBeside(destination) }

    public func goTo(_ root: any NavKey, above: [any NavKey]) {
        if inside(AnyNavKey(root)) {
            inner.setKeys(([root] + above).map { AnyNavKey($0) })
        } else {
            outer.goTo(root, above: above)
        }
    }

    public func back() {
        if inner.count > 1 { inner.pop() } else { outer.back() }
    }
}
