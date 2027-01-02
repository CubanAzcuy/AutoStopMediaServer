import FeatureHomeApi
import FeatureLibraryApi
import FeatureMainApi
import FeatureSearchApi
import SwiftMultiplatformNavigation

/// The lists the terminal has. Home opens Movies: there is no Home here.
public enum BrowseTab: String, CaseIterable {
    case movies, shows, search

    public init(_ tab: MainTab) {
        self =
            switch tab {
                case .shows: .shows
                case .search: .search
                case .home, .movies: .movies
            }
    }

    /// The tab a key is the screen of; nil for a key that is no tab.
    public init?(key: any NavKey) {
        switch key {
            case is Shows: self = .shows
            case is Search: self = .search
            case is Movies, is Home: self = .movies
            default: return nil
        }
    }

    public var label: String {
        switch self {
            case .movies: "Movies"
            case .shows: "Shows"
            case .search: "Search"
        }
    }

    public var mainTab: MainTab {
        switch self {
            case .movies: .movies
            case .shows: .shows
            case .search: .search
        }
    }

    /// The tab that Tab goes to, and the one Shift-Tab goes to.
    public var next: BrowseTab {
        Self.allCases[((Self.allCases.firstIndex(of: self) ?? 0) + 1) % Self.allCases.count]
    }
    public var previous: BrowseTab {
        Self.allCases[
            ((Self.allCases.firstIndex(of: self) ?? 0) + Self.allCases.count - 1)
                % Self.allCases.count
        ]
    }
}
