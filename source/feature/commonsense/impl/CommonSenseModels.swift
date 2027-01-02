import CorePresenter
import CoreUILogic

/// The Common Sense page: a sync (its line's second line, `syncDetail`: how far it's got), the
/// titles it `couldNotFind`, then `allTitles`. OK on any title opens `titleSheet` (link its review,
/// set its age yourself), then `linkSheet` or `agePicker`. `notice`: what just happened ("Looking
/// up Heat…").
public struct CommonSenseState: UiState {
    public var loading: Bool
    public var syncDetail: String?
    /// What's typed in the search field.
    public var query: String
    /// Which kinds are listed.
    public var kind: TitleKind
    public var couldNotFind: [TitleLine]
    public var allTitles: [TitleLine]
    /// What `allTitles` file under, in the same order (for the A–Z rail).
    public var sortNames: [String]
    public var titleSheet: TitleSheet?
    public var linkSheet: LinkSheet?
    public var agePicker: OwnAgePicker?
    public var notice: String?

    /// Where each letter starts in `allTitles` (the A–Z rail).
    public var letters: LetterIndex { letterIndexOf(sortNames) }

    public init(
        loading: Bool = true,
        syncDetail: String? = nil,
        query: String = "",
        kind: TitleKind = .all,
        couldNotFind: [TitleLine] = [],
        allTitles: [TitleLine] = [],
        sortNames: [String] = [],
        titleSheet: TitleSheet? = nil,
        linkSheet: LinkSheet? = nil,
        agePicker: OwnAgePicker? = nil,
        notice: String? = nil,
    ) {
        self.loading = loading
        self.syncDetail = syncDetail
        self.query = query
        self.kind = kind
        self.couldNotFind = couldNotFind
        self.allTitles = allTitles
        self.sortNames = sortNames
        self.titleSheet = titleSheet
        self.linkSheet = linkSheet
        self.agePicker = agePicker
        self.notice = notice
    }
}

/// One title: `title`, a second line (`detail`: year, kind, where it stands), the badge's `age`
/// (your own when `isOwnAge`, shown in red; else Common Sense's).
public struct TitleLine: Hashable, Sendable {
    public var itemId: String
    public var title: String
    public var detail: String
    public var age: Int?
    public var isOwnAge: Bool
}

/// What can be done for `title`: `summary` (the age in use, and where it's from), then `actions`.
public struct TitleSheet: Hashable, Sendable {
    public var title: String
    public var summary: String
    public var actions: [SheetAction]
}

/// One thing to do: `label`, and what OK sends (`onOk`).
public struct SheetAction: Hashable, Sendable {
    public var label: String
    public var onOk: CommonSenseEvent
}

/// Setting `title`'s age by hand: `ages` to pick from, `selected` (the one set now, if any).
public struct OwnAgePicker: Hashable, Sendable {
    public var title: String
    public var ages: [Int]
    public var selected: Int?
}

/// Linking `title`'s review by hand: `address` (starts as the current or likeliest page), `notice`
/// (why it won't do).
public struct LinkSheet: Hashable, Sendable {
    public var title: String
    public var address: String
    public var notice: String?
}

public enum CommonSenseEvent: UiEvent, Hashable {
    case syncClicked
    case queryChanged(String)
    case kindPicked(TitleKind)
    case titleClicked(String)
    case linkReviewClicked
    case setAgeClicked
    case clearAgeClicked
    case agePicked(Int)
    case addressChanged(String)
    case lookUpClicked
    case sheetClosed
    case backPressed
}

/// Which titles are listed.
public enum TitleKind: CaseIterable, Hashable, Sendable {
    case all, movies, shows

    public var label: String {
        switch self {
            case .all: "All"
            case .movies: "Movies"
            case .shows: "Shows"
        }
    }
}
