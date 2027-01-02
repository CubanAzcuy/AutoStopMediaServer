/// One action of a platform alert, or one row of `PlatformSheetRows`.
public struct PlatformChoice {
    public let label: String
    /// Undoes or ends something: a platform may draw it in red.
    public let destructive: Bool
    public let action: () -> Void
    /// A second line under the label, where rows have one.
    public let detail: String?

    public init(
        _ label: String,
        destructive: Bool = false,
        detail: String? = nil,
        action: @escaping () -> Void,
    ) {
        self.detail = detail
        self.label = label
        self.destructive = destructive
        self.action = action
    }
}
