import CorePresenter
import CoreUILogic

/// The grid look's search: what's typed (`query`), and what matches (`results`; nil before a search). `message`: "Looking…", "Nothing called
/// that", or a hint, in place of tiles.
public struct GridSearchState: UiState {
    public var query: String
    public var results: [ShelfCard]?
    public var message: String?
    /// Why OK on a tile didn't play it (a sheet until OK); nil otherwise.
    public var notice: String?
    /// A timed account's "Time's up": why (blocks the page until OK); nil otherwise.
    public var timeUp: String?

    public init(
        query: String = "",
        results: [ShelfCard]? = nil,
        message: String? = nil,
        notice: String? = nil,
        timeUp: String? = nil,
    ) {
        self.query = query
        self.results = results
        self.message = message
        self.notice = notice
        self.timeUp = timeUp
    }
}

public enum GridSearchEvent: UiEvent {
    case queryChanged(String)
    /// A tile's OK.
    case play(String)
    /// OK on the sheet saying why a tile didn't play.
    case noticeClosed
    /// OK on "Time's up": the session ends.
    case timeUpOk
    /// The phone style's way back (a TV uses the remote's Back).
    case backClicked
}
