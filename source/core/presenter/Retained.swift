import CoreBasics
import SwiftMultiplatformRuntime

// These and `StartedEffect` are not marked `@Composable`, as the library's own `remember` is not:
// `siteKey` tells two calls apart by the statement in the presenter that made them, and inside a
// composable of their own that would always be the same one.

/// What a screen's presenter keeps while the screen is on the back stack: one for each screen, in
/// its `ViewModelStore`. So it outlives another screen on top and a new Android activity.
final class RetainedStore: ViewModel {
    private var values: [AnyHashable: Any] = [:]

    func value<T>(_ key: AnyHashable, _ make: () -> T) -> (value: T, isNew: Bool) {
        if let kept = values[key] as? T { return (kept, false) }
        let new = make()
        values[key] = new
        return (new, true)
    }
}

/// Like `remember`, but as long as the screen is on the back stack. A value is found by the line of
/// code that asks for it and not by the place in the layout, so it also stays when the screen moves
/// to another column. A line that runs more than once for one screen, as in a loop, needs a `key`.
public func rememberRetained<T>(
    key: AnyHashable = 0,
    file: StaticString = #fileID,
    line: UInt = #line,
    column: UInt = #column,
    _ make: () -> T,
) -> T {
    retained([siteKey(file, line, column), key], make).value
}

/// `rememberRetained` for state that is also written down, for when the system stops the app in the
/// background.
public func rememberRetainedSaveable<T: Codable>(
    key: AnyHashable = 0,
    file: StaticString = #fileID,
    line: UInt = #line,
    column: UInt = #column,
    _ initial: () -> T,
) -> MutableState<T> {
    let (state, isNew) = retained([siteKey(file, line, column), key]) { mutableStateOf(initial()) }
    // Only new state takes what was saved: what was kept is newer.
    let saver = Saver<MutableState<T>, String>(
        save: {
            (try? JSONEncoder().encode([$0.value])).map { String(decoding: $0, as: UTF8.self) }
        },
        restore: { saved in
            if isNew, let value = try? JSONDecoder().decode([T].self, from: Data(saved.utf8)).first
            {
                state.value = value
            }
            return state
        },
    )
    _ = rememberSaveable(
        ObjectIdentifier(state),
        key,
        saver: saver,
        file: file,
        line: line,
        column: column,
    ) { state }
    return state
}

private func retained<T>(_ key: AnyHashable, _ make: () -> T) -> (value: T, isNew: Bool) {
    viewModel(RetainedStore.self) { RetainedStore() }.value(key, make)
}
