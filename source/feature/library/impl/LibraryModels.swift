import CorePresenter
import CoreUILogic
import FeatureMainApi

/// The Movies or the Shows tab: every one of the user's titles of that kind, A–Z.
public struct LibraryState: UiState {
    public var stage: LibraryStage

    public init(stage: LibraryStage) {
        self.stage = stage
    }
}

public enum LibraryStage: Equatable, Sendable {
    /// What the loading board says while loading.
    case loading(LoadingMessage)
    /// Why it failed.
    case failed(String)
    /// The titles (none: an empty library). `letters`: where each letter of the A–Z rail starts in `cards`.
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

/// The tab's events. It has none beyond the shared click and retry.
public enum LibraryEvent: SharedEvents {
    case itemClicked(String)
    /// Loads again after a failure.
    case retryClicked
}
