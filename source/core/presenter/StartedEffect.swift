import SwiftMultiplatformRuntime

/// Does `work` while the screen is shown: from the start when it opens, comes back or `key`
/// changes, and cancelled when it is covered, the app goes to the background or `key` changes. Work
/// for something the state asks for has that as its key: a new value stops the old work by itself.
///
/// Read the key before the effect, not inside it: the work starts a moment later, when the state
/// can already be the next one. After an `await`, look at `Task.isCancelled` before changing
/// anything.
public func StartedEffect(
    _ key: AnyHashable,
    file: StaticString = #fileID,
    line: UInt = #line,
    column: UInt = #column,
    _ work: @escaping @MainActor () async -> Void,
) {
    LifecycleStartEffect(key, file: file, line: line, column: column) {
        let task = Task { @MainActor in await work() }
        return { task.cancel() }
    }
}
