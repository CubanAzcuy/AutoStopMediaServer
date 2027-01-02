import CorePresenter
import CoreUILogic
import FeatureMainApi
import SdkApi

/// The Home tab. `notice`: why a title that was clicked didn't play (a sheet until OK). `timeUp`:
/// what a timed account's "Time's up" popup says (it blocks the page until OK). Both nil otherwise.
public struct HomeState: UiState {
    public var stage: HomeStage
    public var notice: String?
    public var timeUp: String?

    public init(stage: HomeStage, notice: String? = nil, timeUp: String? = nil) {
        self.stage = stage
        self.notice = notice
        self.timeUp = timeUp
    }
}

/// What is on the page.
public enum HomeStage: Hashable, Sendable {
    /// The first load: what the loading board says.
    case loading(LoadingMessage)
    /// The load failed, and there is nothing from before to show.
    case failed(String)
    /// The usual look: the spotlight's cards (none: no spotlight), then the shelves in the server's
    /// order. Empty shelves are left out.
    case rows(spotlight: [ShelfCard], shelves: [HomeShelf])
    /// The grid look (a sub account's): one grid of posters, shortest first; `available` says which
    /// can play in the time left.
    case grid([ShelfCard])
}

/// One row: its title and cards.
public struct HomeShelf: Hashable, Sendable {
    public var key: ShelfKey
    public var title: String
    public var cards: [ShelfCard]

    public init(key: ShelfKey, title: String, cards: [ShelfCard]) {
        self.key = key
        self.title = title
        self.cards = cards
    }
}

/// Home's own events, on top of the `SharedEvents` every tab under Main has.
public enum HomeEvent: SharedEvents {
    /// The grid look's Search button: its own search, full screen.
    case searchClicked
    case itemClicked(String)
    /// Loads again after a failure.
    case retryClicked
    /// OK on the sheet saying why a title didn't play.
    case noticeClosed
    /// OK on "Time's up": the session ends.
    case timeUpOk
}
