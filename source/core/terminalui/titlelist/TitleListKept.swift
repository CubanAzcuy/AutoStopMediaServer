import CoreUILogic
import SwiftMultiplatformRuntime

/// What one list of titles keeps while its screen is on the stack, also while the player covers it:
/// the selected row, the show that is open in place of the list with its episode rows, and a store
/// for each title's page, so that every page keeps its own things.
public final class TitleListKept: ViewModel {
    /// How many titles' pages are kept; the one looked at longest ago goes first.
    private let titlesKept = 24
    public let rows = RowsKept()
    /// The show whose episodes are in the left panel instead of the list; nil: the list.
    public let openShow = mutableStateOf(ShelfCard?.none)
    /// The selection among the open show's episodes.
    public private(set) var episodes = RowsKept()
    private var showStoreKept: SimpleViewModelStoreOwner?
    private var titles: [(id: String, store: SimpleViewModelStoreOwner)] = []

    public override init() {}

    /// The store of the open show's own page.
    public var showStore: SimpleViewModelStoreOwner {
        if let showStoreKept { return showStoreKept }
        let made = SimpleViewModelStoreOwner()
        showStoreKept = made
        return made
    }

    /// Back to the list: what the show's page and its episode list kept goes.
    public func closeShow() {
        openShow.value = nil
        showStoreKept?.viewModelStore.clear()
        showStoreKept = nil
        episodes = RowsKept()
    }

    /// The store of the page of the title `id`.
    public func title(_ id: String) -> SimpleViewModelStoreOwner {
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

    public override func onCleared() {
        showStoreKept?.viewModelStore.clear()
        for title in titles { title.store.viewModelStore.clear() }
    }
}
