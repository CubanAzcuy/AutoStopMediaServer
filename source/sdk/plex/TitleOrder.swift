import CoreBasics
import SdkApi

extension Array where Element == MediaItem {
    /// A to Z by sort title, ignoring case and accents: "Élite" and "eXistenZ" are among the Es.
    func sortedByTitle() -> [MediaItem] {
        let locale = Locale.current
        return sorted { titleComesBefore($0.sortName, $1.sortName, locale: locale) }
    }
}
