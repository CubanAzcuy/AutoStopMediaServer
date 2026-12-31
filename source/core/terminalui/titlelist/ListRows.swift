import CoreUILogic

/// What the left panel lists, as a tab's presenter has it.
public struct ListRows {
    public var title: String
    public var cards: [ShelfCard] = []
    /// Shown with a spinner instead of the list.
    public var waiting: String?
    public var failure: String?
    public var failureHint: String?
    /// Said when there is no card.
    public var nothing: String
    /// Lines above the list.
    public var notes: [String] = []

    public init(title: String, nothing: String) {
        self.title = title
        self.nothing = nothing
    }
}
