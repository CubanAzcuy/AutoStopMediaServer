import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// One list's selection, what was in it when the selection was set, and the words finding in it.
public final class RowsKept {
    public let list = ListState()
    public var ids: [String]?
    public let find = mutableStateOf("")

    public init() {}
}
