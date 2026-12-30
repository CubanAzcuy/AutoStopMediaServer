import CoreNavigation
import FeatureHomeApi
import FeatureLibraryApi
import FeatureMainApi
import FeatureSearchApi
import SdkApi
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime

/// The lists the terminal has. Home and Search open Movies: its find box is the search here.
enum BrowseTab: String, CaseIterable {
    case movies, shows

    init(_ tab: MainTab) { self = tab == .shows ? .shows : .movies }

    /// The tab a key is the screen of; nil for a key that is no tab.
    init?(key: any NavKey) {
        switch key {
        case is Shows: self = .shows
        case is Movies, is Home, is Search: self = .movies
        default: return nil
        }
    }

    var label: String { self == .movies ? "Movies" : "Shows" }
    var type: LibraryType { self == .movies ? .movies : .shows }
    var mainTab: MainTab { self == .movies ? .movies : .shows }
    var other: BrowseTab { self == .movies ? .shows : .movies }
}

/// What the signed-in screen keeps while it is on the stack: which list shows, the title a presenter asked to show, and each list's and
/// title's own store, so that the two lists and every title's page keep their own things.
final class BrowseKept: ViewModel {
    /// How many titles' pages are kept; the one looked at longest ago goes first.
    private let titlesKept = 24
    let tab: MutableState<BrowseTab>
    let wanted = mutableStateOf(String?.none)
    private var lists: [BrowseTab: SimpleViewModelStoreOwner] = [:]
    private var titles: [(id: String, store: SimpleViewModelStoreOwner)] = []

    init(tab: BrowseTab) {
        self.tab = mutableStateOf(tab)
    }

    func list(_ tab: BrowseTab) -> SimpleViewModelStoreOwner {
        if let kept = lists[tab] { return kept }
        let made = SimpleViewModelStoreOwner()
        lists[tab] = made
        return made
    }

    func title(_ id: String) -> SimpleViewModelStoreOwner {
        if let at = titles.firstIndex(where: { $0.id == id }) {
            let kept = titles.remove(at: at)
            titles.append(kept)
            return kept.store
        }
        let made = SimpleViewModelStoreOwner()
        titles.append((id, made))
        while titles.count > titlesKept { titles.removeFirst().store.viewModelStore.clear() }
        return made
    }

    override func onCleared() {
        for store in lists.values { store.viewModelStore.clear() }
        for title in titles { title.store.viewModelStore.clear() }
    }
}

/// The navigator under the signed-in screen, as the app's `ShellNavigator` is: a tab changes the list, a title is selected in it (its page is
/// always beside the list), and anything else goes to the app's own stack.
final class BrowseNavigator: Navigator {
    private let kept: BrowseKept
    private let outer: any Navigator

    init(kept: BrowseKept, outer: any Navigator) {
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
        if let tab = BrowseTab(key: root) { kept.tab.value = tab } else { outer.goTo(root, above: above) }
    }

    func back() { outer.back() }
}
