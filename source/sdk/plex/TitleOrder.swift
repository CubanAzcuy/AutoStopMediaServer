import Foundation
import SdkApi

extension Array where Element == MediaItem {
    /// A to Z by sort title, ignoring case and accents: "Élite" and "eXistenZ" are among the Es.
    /// Foundation's comparison in the user's locale, which the app already links for JSON.
    func sortedByTitle() -> [MediaItem] {
        let locale = Locale.current
        return sorted { first, second in
            first.sortName.compare(second.sortName, options: [.caseInsensitive, .diacriticInsensitive], range: nil,
                                   locale: locale) == .orderedAscending
        }
    }
}
