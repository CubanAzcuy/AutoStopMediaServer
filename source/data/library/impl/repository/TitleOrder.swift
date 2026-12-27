import Foundation
import SdkApi

extension Array where Element == MediaItem {
    /// This A–Z list (by sort title, as the server sent it) with `added` put in their places; the list's own order is left as it is.
    func withInTitleOrder(_ added: [MediaItem]) -> [MediaItem] {
        if added.isEmpty { return self }
        let locale = Locale.current
        var merged = self
        for title in added {
            let after = merged.firstIndex { listed in
                listed.sortName.compare(title.sortName, options: [.caseInsensitive, .diacriticInsensitive], range: nil,
                                        locale: locale) == .orderedDescending
            }
            merged.insert(title, at: after ?? merged.count)
        }
        return merged
    }
}
