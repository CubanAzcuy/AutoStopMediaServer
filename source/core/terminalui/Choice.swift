import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// One row to choose: what it says, and a quieter word after it.
public struct Choice: Hashable {
    public var id: String
    public var label: String
    public var detail: String?
    public var color: Color?

    public init(id: String, label: String, detail: String? = nil, color: Color? = nil) {
        self.id = id
        self.label = label
        self.detail = detail
        self.color = color
    }
}
