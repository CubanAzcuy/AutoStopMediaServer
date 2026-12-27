/// One action of a `PlatformChoiceDialog`.
public struct PlatformChoice {
    public let label: String
    /// Undoes or ends something: a platform may draw it in red.
    public let destructive: Bool
    public let action: () -> Void

    public init(_ label: String, destructive: Bool = false, action: @escaping () -> Void) {
        self.label = label
        self.destructive = destructive
        self.action = action
    }
}
