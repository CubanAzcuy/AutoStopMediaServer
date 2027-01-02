import CoreNavigation
import FeatureMainApi
import SwiftMultiplatformNavigation

/// The navigator under the signed-in screen, as the app's `ShellNavigator` is: a tab changes the
/// list, a title is selected in it (its page is always beside the list), and anything else goes to
/// the app's own stack.
final class BrowseNavigator: Navigator {
    private let kept: MainKept
    private let outer: any Navigator

    init(kept: MainKept, outer: any Navigator) {
        self.kept = kept
        self.outer = outer
    }

    func push(_ destination: any NavKey) {
        if let title = destination as? TitleDetails {
            kept.wanted.value = title.itemId
        } else if let tab = BrowseTab(key: destination) {
            kept.tab.value = tab
        } else {
            outer.push(destination)
        }
    }

    func showBeside(_ destination: any NavKey) {}

    func goTo(_ root: any NavKey, above: [any NavKey]) {
        if let tab = BrowseTab(key: root) {
            kept.tab.value = tab
        } else {
            outer.goTo(root, above: above)
        }
    }

    func back() { outer.back() }
}
