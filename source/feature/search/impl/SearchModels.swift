import CorePresenter
import CoreUILogic
import FeatureMainApi

/// The Search tab, under Main's search field (the TV style) or with a field of its own (the phone
/// style). The screen shows one of: `working` (after search was pressed or something was said: what
/// it's doing, "Searching for “dune”…"), `results`, `error` (it failed), or a hint (nothing asked
/// yet). Typing searches quietly: the last results stay until new ones come. `modelNote` says how
/// the on-device model is doing, if it matters.
public struct SearchState: UiState {
    /// What's in the search field.
    public var query: String
    public var working: String?
    public var error: String?
    public var results: SearchResults?
    public var modelNote: String?
    /// Why OK on a card didn't play it (a sheet until OK); nil otherwise.
    public var notice: String?
    /// A timed account's "Time's up": why (blocks the page until OK); nil otherwise.
    public var timeUp: String?
    /// The button that asks the model what the words in the field describe; nil: not offered. The
    /// Kotlin app asks the model what was said into the mic; here there is no speech recogniser
    /// yet, so typed words can be asked this way.
    public var askModel: String?

    public init(
        query: String = "",
        working: String? = nil,
        error: String? = nil,
        results: SearchResults? = nil,
        modelNote: String? = nil,
        notice: String? = nil,
        timeUp: String? = nil,
        askModel: String? = nil,
    ) {
        self.query = query
        self.working = working
        self.error = error
        self.results = results
        self.modelNote = modelNote
        self.notice = notice
        self.timeUp = timeUp
        self.askModel = askModel
    }
}

/// What a search found: `heading` says what was searched ("Results for dune", or "Best matches" for
/// a spoken search), `heard` what was asked and `guesses` the titles the model named for it (asked
/// only), and the `cards`; when there are none, `nothingFound` says so.
public struct SearchResults: Hashable, Sendable {
    public var heading: String
    public var heard: String?
    public var guesses: String?
    public var nothingFound: String
    public var cards: [ShelfCard]

    public init(
        heading: String,
        heard: String?,
        guesses: String?,
        nothingFound: String,
        cards: [ShelfCard],
    ) {
        self.heading = heading
        self.heard = heard
        self.guesses = guesses
        self.nothingFound = nothingFound
        self.cards = cards
    }
}

/// The Search tab's own events, on top of the shared click.
public enum SearchEvent: SharedEvents {
    case itemClicked(String)
    /// OK on the sheet saying why a card didn't play.
    case noticeClosed
    /// OK on "Time's up": the session ends.
    case timeUpOk
    /// The phone style's own field: typed, or (`submitted`) the keyboard's search key.
    case queryChanged(String, submitted: Bool)
    /// The words in the field are a description: ask the model which titles they mean.
    case askModelClicked
}
