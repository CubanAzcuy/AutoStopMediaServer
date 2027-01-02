/// Whether `first` comes before `second` in a list of titles: in the user's language, ignoring case
/// and accents ("Élite" and "eXistenZ" are among the Es).
public func titleComesBefore(_ first: String, _ second: String, locale: Locale = .current) -> Bool {
    first.compare(
        second,
        options: [.caseInsensitive, .diacriticInsensitive],
        range: nil,
        locale: locale,
    ) == .orderedAscending
}
