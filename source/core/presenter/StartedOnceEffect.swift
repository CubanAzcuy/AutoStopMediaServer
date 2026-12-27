import SwiftMultiplatformRuntime

/// Which key's work has finished, kept as long as the screen is on the back stack.
private final class FinishedWork {
    var key: AnyHashable?
}

/// Does `work` once for each screen: after it has finished, coming back to the screen doesn't run it again, until the screen is popped or `key`
/// changes. Only a finished one counts: cut off half way (the screen was covered), it runs again next time. To load again on purpose, pass a kept
/// counter as the key.
public func StartedOnceEffect(_ key: AnyHashable = 0, file: StaticString = #fileID, line: UInt = #line, column: UInt = #column,
                              _ work: @escaping @MainActor () async -> Void) {
    let finished = rememberRetained(file: file, line: line, column: column) { FinishedWork() }
    StartedEffect(key, file: file, line: line, column: column) {
        guard finished.key != key else { return }
        finished.key = nil
        await work()
        if !Task.isCancelled { finished.key = key }
    }
}
