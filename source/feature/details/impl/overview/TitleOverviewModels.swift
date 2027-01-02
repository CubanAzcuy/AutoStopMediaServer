import CorePresenter
import CoreStorageApi
import CoreUILogic
import DataLibraryApi

/// The overview: one of `info` (loaded), `error` (failed) or `loadingMessage` (loading). Then the
/// age badge (`review`, `ownAge`), `buttons`, and the whole description when `overviewOpen`.
public struct TitleOverviewState: UiState {
    public var loadingMessage: LoadingMessage?
    public var error: String?
    public var info: MovieItemInfo?
    public var review: CommonSenseReview?
    public var ownAge: Int?
    public var buttons: [DetailsButton] = []
    /// A timed account's time left ("42 min left"), or why the title can't play now.
    public var timeNote: String?
    public var overviewOpen = false
    /// A timed account's "Time's up" (blocks the page until OK); nil otherwise.
    public var timeUp: EndReason?
}

public enum TitleOverviewEvent: UiEvent {
    /// OK on a button: play, start over, or favourite.
    case buttonClicked(DetailsAction)
    case overviewShown(open: Bool)
    /// OK on "Time's up": the session ends.
    case timeUpOk
    /// Loads again after a failure.
    case retryClicked
    /// The phone's back button.
    case backClicked
}
