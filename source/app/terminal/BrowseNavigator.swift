import CoreNavigation
import CoreUILogic
import FeatureHomeApi
import FeatureLibraryApi
import FeatureMainApi
import FeatureSearchApi
import SdkApi
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The lists the terminal has. Home opens Movies: there is no Home here.
enum BrowseTab: String, CaseIterable {
    case movies, shows, search

    init(_ tab: MainTab) {
        self = switch tab {
        case .shows: .shows
        case .search: .search
        case .home, .movies: .movies
        }
    }

    /// The tab a key is the screen of; nil for a key that is no tab.
    init?(key: any NavKey) {
        switch key {
        case is Shows: self = .shows
        case is Search: self = .search
        case is Movies, is Home: self = .movies
        default: return nil
        }
    }

    var label: String {
        switch self {
        case .movies: "Movies"
        case .shows: "Shows"
        case .search: "Search"
        }
    }

    var mainTab: MainTab {
        switch self {
        case .movies: .movies
        case .shows: .shows
        case .search: .search
        }
    }

    /// The tab that Tab goes to, and the one Shift-Tab goes to.
    var next: BrowseTab { Self.allCases[(Self.allCases.firstIndex(of: self)! + 1) % Self.allCases.count] }
    var previous: BrowseTab { Self.allCases[(Self.allCases.firstIndex(of: self)! + Self.allCases.count - 1) % Self.allCases.count] }
}

/// One list's selection, what was in it when the selection was set, and the words finding in it.
final class RowsKept {
    let list = ListState()
    var ids: [String]?
    let find = mutableStateOf("")
}

/// What the signed-in screen keeps while it is on the stack: which list shows, the title a presenter asked to show, and each list's and
/// title's own store, so that the two lists and every title's page keep their own things.
final class BrowseKept: ViewModel {
    /// How many titles' pages are kept; the one looked at longest ago goes first.
    private let titlesKept = 24
    let tab: MutableState<BrowseTab>
    let wanted = mutableStateOf(String?.none)
    /// The show whose episodes are in the left panel instead of each tab's list; nil: the list.
    private var shows: [BrowseTab: MutableState<ShelfCard?>] = [:]
    private var lists: [BrowseTab: SimpleViewModelStoreOwner] = [:]
    private var titles: [(id: String, store: SimpleViewModelStoreOwner)] = []

    init(tab: BrowseTab) {
        self.tab = mutableStateOf(tab)
    }

    private var rows: [String: RowsKept] = [:]
    private var showStores: [BrowseTab: SimpleViewModelStoreOwner] = [:]

    /// The selection of the list called `name`, kept while the player covers the screen.
    func rows(_ name: String) -> RowsKept {
        if let kept = rows[name] { return kept }
        let made = RowsKept()
        rows[name] = made
        return made
    }

    /// The store of the open show's own page.
    func showStore(_ tab: BrowseTab) -> SimpleViewModelStoreOwner {
        if let kept = showStores[tab] { return kept }
        let made = SimpleViewModelStoreOwner()
        showStores[tab] = made
        return made
    }

    /// Back to the tab's list: what the show's page and its episode list kept goes.
    func closeShow(_ tab: BrowseTab) {
        openShow(tab).value = nil
        showStores.removeValue(forKey: tab)?.viewModelStore.clear()
        rows[Self.episodes(tab)] = nil
    }

    static func episodes(_ tab: BrowseTab) -> String { "episodes of \(tab.rawValue)" }

    func openShow(_ tab: BrowseTab) -> MutableState<ShelfCard?> {
        if let kept = shows[tab] { return kept }
        let made = mutableStateOf(ShelfCard?.none)
        shows[tab] = made
        return made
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
        for store in showStores.values { store.viewModelStore.clear() }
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
