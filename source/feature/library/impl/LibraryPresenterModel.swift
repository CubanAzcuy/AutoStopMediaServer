import CoreNavigation
import CorePresenter
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// What the last load came to. `sortNames`: the cards' as they're ordered; `loaded`: the
/// how-many-th list this is.
enum LibraryCollection: Equatable {
    case loaded(cards: [ShelfCard], sortNames: [String], letters: LetterIndex, number: Int)
    case failed(String)
}

/// One showing's load: of whose session, and the how-many-th try.
struct LibraryLoad: Hashable {
    var session: ObjectIdentifier
    var attempt: Int
}

/// A loaded list, ready to show: each title once.
struct LibraryCards: Sendable {
    let cards: [ShelfCard]
    let sortNames: [String]
    let letters: LetterIndex

    init(_ items: [MediaItem]) {
        var seen = Set<String>()
        let once = items.filter { seen.insert($0.id).inserted }
        sortNames = once.map(\.sortName)
        cards = once.map(shelfCardOf)
        letters = letterIndexOf(sortNames)
    }
}

/// The cards on screen.
struct LibraryShown {
    var cards: [ShelfCard] = []
    var sortNames: [String] = []
    var letters: LetterIndex = [:]
}
