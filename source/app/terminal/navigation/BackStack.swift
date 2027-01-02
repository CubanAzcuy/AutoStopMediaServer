import CoreNavigation
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime

/// One screen on the terminal's back stack: its key, and what its presenters keep while it is there
/// (`rememberRetained`).
final class StackEntry {
    let number: Int
    let key: any NavKey
    let retained = SimpleViewModelStoreOwner()

    let id: AnyNavKey

    init(number: Int, key: any NavKey) {
        self.number = number
        self.key = key
        id = AnyNavKey(key)
    }
}

/// The screens that are open, the last one showing. A screen that leaves the stack loses what it
/// kept. Main thread only.
final class TerminalBackStack {
    private let state: MutableState<[StackEntry]>
    private var made = 0

    init(first: any NavKey) {
        state = mutableStateOf([StackEntry(number: 0, key: first)])
    }

    /// Snapshot state: a composable that reads it is up to date.
    var entries: [StackEntry] { state.value }
    var top: StackEntry { state.value[state.value.count - 1] }

    /// A key that stays keeps its entry, and so what its screen kept.
    func setKeys(_ keys: [any NavKey]) {
        guard !keys.isEmpty else { return }
        var old = state.value
        var next: [StackEntry] = []
        for key in keys {
            let id = AnyNavKey(key)
            if next.contains(where: { $0.id == id }) { continue }
            if let at = old.firstIndex(where: { $0.id == id }) {
                next.append(old.remove(at: at))
            } else {
                made += 1
                next.append(StackEntry(number: made, key: key))
            }
        }
        for gone in old { gone.retained.viewModelStore.clear() }
        state.value = next
    }

    func push(_ key: any NavKey) {
        let id = AnyNavKey(key)
        setKeys(entries.filter { $0.id != id }.map(\.key) + [key])
    }

    func remove(_ entry: StackEntry) {
        guard entries.count > 1, entries.first !== entry else { return }
        setKeys(entries.filter { $0 !== entry }.map(\.key))
    }

    func clear() {
        for entry in entries { entry.retained.viewModelStore.clear() }
    }
}
