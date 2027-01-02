import CoreBasics

// Jumping quickly in a long A–Z list: a find field (the titles that match what's typed, best first)
// and type-ahead (letters typed on a keyboard jump to the first title that starts with them). The
// Kotlin app has neither.

/// Type-ahead starts over after this long without a letter.
public let typeAheadPause: Duration = .seconds(1)

/// `text` as matching compares it: no case, no accents ("Amélie" → "amelie").
public func foldedForFind(_ text: String) -> String {
    var plain = String.UnicodeScalarView()
    for scalar in text.decomposedStringWithCanonicalMapping.unicodeScalars
    where scalar.properties.generalCategory != .nonspacingMark {
        plain.append(scalar)
    }
    return String(plain).lowercased()
}

/// Where the titles that match `query` are in `titles` (and `sortNames`, the same titles as they're
/// ordered), best first: those that start with it, then those with a word that does, then (two
/// letters and up) those that just contain it. Within each, the order given. Everything when
/// `query` is blank.
public func titlesMatching(_ query: String, titles: [String], sortNames: [String]) -> [Int] {
    let wanted = foldedForFind(query).trimmingCharacters(in: .whitespaces)
    if wanted.isEmpty { return Array(titles.indices) }
    var starts: [Int] = []
    var wordStarts: [Int] = []
    var inside: [Int] = []
    for index in titles.indices {
        let title = foldedForFind(titles[index])
        if title.hasPrefix(wanted)
            || (index < sortNames.count && foldedForFind(sortNames[index]).hasPrefix(wanted))
        {
            starts.append(index)
        } else if startsAWord(wanted, in: title) {
            wordStarts.append(index)
        } else if wanted.count > 1 && title.contains(wanted) {
            inside.append(index)
        }
    }
    return starts + wordStarts + inside
}

/// Whether a word of `title` (both folded) starts with `wanted`: "knight" in "the dark knight",
/// "man" in "spider-man".
private func startsAWord(_ wanted: String, in title: String) -> Bool {
    var previous: Character = " "
    var index = title.startIndex
    while index < title.endIndex {
        if !previous.isLetter && !previous.isNumber && title[index...].hasPrefix(wanted) {
            return true
        }
        previous = title[index]
        index = title.index(after: index)
    }
    return false
}

/// The first title that starts with `typed`, by its sort name ("Batman" for "The Batman"), else by
/// its name; nil when none does.
public func typeAheadIndex(_ typed: String, titles: [String], sortNames: [String]) -> Int? {
    let wanted = foldedForFind(typed)
    if wanted.isEmpty { return nil }
    return sortNames.firstIndex { foldedForFind($0).hasPrefix(wanted) }
        ?? titles.firstIndex { foldedForFind($0).hasPrefix(wanted) }
}

/// What has been typed so far, and when the last letter came.
public struct TypeAhead: Equatable, Sendable {
    public var typed: String
    public var at: Duration

    public init(typed: String = "", at: Duration = .zero) {
        self.typed = typed
        self.at = at
    }

    /// With `character` typed at `time`: added on, or the start of a new word after a pause.
    public func adding(_ character: Character, at time: Duration) -> TypeAhead {
        TypeAhead(typed: (time - at > typeAheadPause ? "" : typed) + String(character), at: time)
    }
}

/// A key as the lists hear it, without the platform's type.
public enum ListKey: Equatable, Sendable {
    /// A letter or a digit (or a space inside a word) for type-ahead.
    case typed(Character)
    /// Ctrl or Cmd with F, or "/": go to the find field.
    case find
}

/// What a key press with `character` means to a list; nil: nothing, leave it to whoever else wants
/// it. A space only goes on with a word being typed (`typing`): otherwise it presses what has the
/// focus.
public func listKeyOf(_ character: Character?, command: Bool, otherModifier: Bool, typing: Bool)
    -> ListKey?
{
    guard let character, !otherModifier else { return nil }
    if command { return character == "f" || character == "F" ? .find : nil }
    if character == "/" { return .find }
    if character.isLetter || character.isNumber { return .typed(character) }
    return character == " " && typing ? .typed(character) : nil
}
