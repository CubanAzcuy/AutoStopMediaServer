import SwiftMultiplatformRuntime

/// The one store a screen keeps for its current owner.
private final class OwnedStore: ViewModel {
    private var owner: AnyHashable?
    private var store = SimpleViewModelStoreOwner()

    func store(of newOwner: AnyHashable) -> SimpleViewModelStoreOwner {
        if owner != newOwner {
            store.viewModelStore.clear()
            owner = newOwner
            store = SimpleViewModelStoreOwner()
        }
        return store
    }

    override func onCleared() { store.viewModelStore.clear() }
}

/// `content` with a store of its own for `owner` (the signed-in session): everything kept inside
/// (screen states, view models) belongs to that owner. A different owner starts empty and the last
/// one's is cleared, so a screen never comes back showing another account's state.
@Composable
public func RetainedFor(_ owner: AnyHashable, content: @escaping () -> Void) {
    // swiftlint:disable:next compose_view_model_injection - this keeps them for a route
    let store = viewModel(OwnedStore.self) { OwnedStore() }.store(of: owner)
    CompositionLocalProvider(LocalViewModelStoreOwner.provides(store)) {
        key(owner) { content() }
    }
}
