import SwiftMultiplatformRuntime

/// Does `work` while the screen is shown and `value` isn't nil: starts when it appears, starts over when it (or `key`) changes, and is cancelled
/// when it goes back to nil.
///
/// Setting `value` to nil inside `work` cancels the rest of `work`: put what comes after in an effect of its own.
public func WhileSetEffect<Value: Hashable>(_ value: Value?, key: AnyHashable = 0, file: StaticString = #fileID, line: UInt = #line,
                                            column: UInt = #column, _ work: @escaping @MainActor (Value) async -> Void) {
    StartedEffect([AnyHashable(value), key], file: file, line: line, column: column) {
        if let value { await work(value) }
    }
}
