import SdkApi

/// One press of search (or the end of speaking): the `text`, whether it was `spoken` (a description
/// to work out a title from, not a title), and its `number`, so searching the same text twice still
/// counts as two.
public struct SearchSubmission: Equatable, Sendable {
    public var text: String
    public var spoken: Bool
    public var number: Int

    public init(text: String, spoken: Bool, number: Int) {
        self.text = text
        self.spoken = spoken
        self.number = number
    }
}

/// What's typed in the search field in Main's bar, for the Search screen under it. Main writes it,
/// the Search presenter collects `text` (debounce it before searching) and `submitted`. Per
/// session: a new user starts with an empty query.
public final class SearchQuery: Sendable {
    public let text = StateHolder("")

    /// The last submission (nil before the first): search now, don't wait for the debounce.
    public let submitted = StateHolder<SearchSubmission?>(nil)

    public init() {}

    /// The latest text; `submitted` when the user pressed search, `spoken` when it came from the
    /// mic.
    public func update(_ text: String, submitted isSubmitted: Bool = false, spoken: Bool = false) {
        self.text.value = text
        if isSubmitted {
            submitted.update { last in
                last = SearchSubmission(
                    text: text,
                    spoken: spoken,
                    number: (last?.number ?? 0) + 1,
                )
            }
        }
    }
}
