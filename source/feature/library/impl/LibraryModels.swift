import CorePresenter
import CoreUILogic
import FeatureMainApi

/// The Movies or the Shows tab: every one of the user's titles of that kind, A–Z.
public struct LibraryState: UiState {
    public var stage: LibraryStage
    /// What's in the find field: the titles shown are those that match it, best first ("" shows
    /// all, A–Z).
    public var find: String
    /// Where type-ahead last landed; nil before the first.
    public var jump: LibraryJump?

    public init(stage: LibraryStage, find: String = "", jump: LibraryJump? = nil) {
        self.stage = stage
        self.find = find
        self.jump = jump
    }
}

/// Letters typed on a keyboard name the card at `index` of the list shown. `number` tells one jump
/// from the next.
public struct LibraryJump: Hashable, Sendable {
    public var index: Int
    public var number: Int

    public init(index: Int, number: Int) {
        self.index = index
        self.number = number
    }
}

public enum LibraryStage: Equatable, Sendable {
    /// What the loading board says while loading.
    case loading(LoadingMessage)
    /// Why it failed.
    case failed(String)
    /// The titles (none: an empty library, or nothing matches `find`). `letters`: where each letter
    /// of the A–Z rail starts in `cards`; empty while finding, when the cards aren't A–Z.
    case loaded(cards: [ShelfCard], letters: LetterIndex)
}

extension LibraryStage: Hashable {
    /// By hand: a `LetterIndex` has no hash of its own. It follows from the cards.
    public func hash(into hasher: inout Hasher) {
        switch self {
            case .loading(let message): hasher.combine(message)
            case .failed(let reason): hasher.combine(reason)
            case .loaded(let cards, _): hasher.combine(cards)
        }
    }
}

/// The tab's events: the shared click, retry, and finding a title.
public enum LibraryEvent: SharedEvents {
    case itemClicked(String)
    /// Loads again after a failure.
    case retryClicked
    /// The find field's words.
    case findChanged(String)
    /// A letter or digit typed on a keyboard while the list is in front.
    case typed(Character)
}
