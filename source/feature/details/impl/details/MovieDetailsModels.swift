import CorePresenter
import CoreStorageApi
import CoreUILogic
import DataLibraryApi
import FeatureMainApi

/// A movie's or show's details page, by section. Everything is ready to show.
///
/// The screen shows one of: `itemInfo` (loaded), `error` (failed), or `loadingMessage` (loading).
/// Loaded, from the top:
/// - `itemInfo`: title art, badges and facts, overview.
/// - `playback`: what Play will use (version, audio, subtitles), as chips; picking one changes it.
/// - `actions`: the buttons (Play / Resume, Restart, Trailer…) and a notice after one failed or
///   didn't fit.
/// - `shelves`: Episodes (a show), Cast & crew, Chapters (a movie), Extras, More like this; each
///   with its kind of row. The page shows before all of them are there (`filling`); a show's come
///   once its episodes have (`episodesLoading`), so that the episodes are first.
/// - `sheet`: the sheet open over the page, if any.
public struct MovieDetailsState: UiState {
    public var loadingMessage: LoadingMessage?
    public var error: String?
    public var itemInfo: MovieItemInfo?
    public var playback = PlaybackChoices()
    public var actions = DetailsActions()
    public var shelves: [DetailsShelfRow] = []
    /// The page is shown and parts of it are still on their way.
    public var filling = false
    public var episodesLoading = false
    public var sheet: DetailsSheet?
    /// Common Sense Media's review, once a sync has found one (the badge; OK opens the breakdown).
    public var commonSense: CommonSenseReview?
    /// The age set by hand: shown in place of Common Sense's, with the mark in red.
    public var ownAge: Int?
    /// Whether OK on the age badge may link a review by hand (the owner only).
    public var canLinkReview = false
    /// A timed account's "Time's up": why (blocks the page until OK); nil otherwise.
    public var timeUp: EndReason?

    /// The shelf of this kind; nil: there is none.
    public subscript(shelf: DetailsShelf) -> ShelfContent? {
        shelves.first { $0.shelf == shelf }?.content
    }
}

/// The top of the page: the badges (rating, resolution, HDR), then `facts`: "1992 · 2h 10m ·
/// Western". The picture addresses are sized for where they're shown.
public struct MovieItemInfo: Hashable, Sendable {
    public var title: String
    public var backdropUrl: String?
    public var logoUrl: String?
    /// The poster, for the background's colours.
    public var posterUrl: String?
    public var badges: [MediaBadge]
    public var facts: String
    public var overview: String?
    public var tagline: String?
}

/// The buttons under the overview, in order, and `notice`: a short message after one failed.
public struct DetailsActions: Hashable, Sendable {
    public var buttons: [DetailsButton] = []
    public var notice: String?
}

/// The sheet open over the page. Back closes it.
public enum DetailsSheet: Hashable, Sendable {
    /// The whole overview.
    case overview
    /// What will play, in full.
    case mediaInfo
    /// Common Sense's breakdown.
    case commonSense(CommonSenseReview)
    /// No review yet: linking its Common Sense page by hand. `address` (starts as the likeliest
    /// page), and `notice` once it's sent ("Looking it up…") or when the address isn't a review
    /// page.
    case linkPage(address: String, notice: String?)
}

/// What a button under the overview does. The screen picks its icon.
public enum DetailsAction: Hashable, Sendable {
    case play, restart, trailer, watched, favorite, mediaInfo
}

/// One button under the overview: what it does, its `label` ("Resume from 42:10"), and whether it's
/// `on` (watched, a favourite).
public struct DetailsButton: Hashable, Sendable {
    public var action: DetailsAction
    public var label: String
    public var on: Bool

    public init(_ action: DetailsAction, _ label: String, on: Bool = false) {
        self.action = action
        self.label = label
        self.on = on
    }
}

/// The page's shelves, in display order. The screen localizes the titles.
public enum DetailsShelf: Hashable, Sendable {
    case episodes, castAndCrew, chapters, extras, moreLikeThis
}

/// What a shelf holds; each kind has its own row (people, stills, or title cards like Home's).
public enum ShelfContent: Hashable, Sendable {
    case people([PersonCardItem])
    case stills([StillCardItem])
    case titles([ShelfCard])
}

/// One shelf; empty ones are left out.
public struct DetailsShelfRow: Hashable, Sendable {
    public var shelf: DetailsShelf
    public var content: ShelfContent
}

/// The page's own events. More like this sends `itemClicked`.
public enum MovieDetailsEvent: SharedEvents {
    case itemClicked(String)
    /// OK on a button under the overview.
    case buttonClicked(DetailsAction)
    /// A version, audio track or subtitles picked, by `id` (nil: subtitles off).
    case optionPicked(PlaybackSetting, id: String?)
    /// OK on a card: the one with `id`, at `index` on its `shelf`.
    case cardClicked(DetailsShelf, index: Int, id: String)
    case overviewClicked
    /// The age badge: the breakdown, or without a review yet, linking its page.
    case commonSenseClicked
    case sheetClosed
    case linkAddressChanged(String)
    case linkLookUpClicked
    /// OK on "Time's up": the session ends.
    case timeUpOk
    /// Loads again after a failure.
    case retryClicked
    /// The phone's back button.
    case backClicked
}
