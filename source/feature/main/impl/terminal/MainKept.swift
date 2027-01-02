import SwiftMultiplatformRuntime

/// What the signed-in screen keeps while it is on the stack: which list shows, the title a
/// presenter asked to show, and a store for each list, so that each keeps its own things (its
/// presenter, its selection, the show that is open in it).
final class MainKept: ViewModel {
    let tab: MutableState<BrowseTab>
    let wanted = mutableStateOf(String?.none)
    private var lists: [BrowseTab: SimpleViewModelStoreOwner] = [:]

    init(tab: BrowseTab) {
        self.tab = mutableStateOf(tab)
    }

    func list(_ tab: BrowseTab) -> SimpleViewModelStoreOwner {
        if let kept = lists[tab] { return kept }
        let made = SimpleViewModelStoreOwner()
        lists[tab] = made
        return made
    }

    override func onCleared() {
        for store in lists.values { store.viewModelStore.clear() }
    }
}
