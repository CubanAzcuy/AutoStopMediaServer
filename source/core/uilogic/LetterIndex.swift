import CoreBasics

// Where each letter starts in an A–Z list, for the letter rail beside it (LetterRail). Made by the
// presenter once the list loads: letterIndexOf(items.map { item in item.sortName }).

/// The rail's first spot: everything that isn't A–Z (numbers, symbols). It always jumps to the top.
public let nonLetter: Character = "#"

private let alphabet: [Character] = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")

/// The rail's spots, in order: `nonLetter` then A to Z.
public let railLetters: [Character] = [nonLetter] + alphabet

/// Where a rail spot jumps to: the list `index` to show. `hasItems`: false when no title starts
/// with it.
public struct LetterStart: Equatable, Sendable {
    public var index: Int
    public var hasItems: Bool

    public init(index: Int, hasItems: Bool) {
        self.index = index
        self.hasItems = hasItems
    }
}

/// Every one of `railLetters` and where it starts. Draw it in the order of `railLetters`.
public typealias LetterIndex = [Character: LetterStart]

/// Where each of `railLetters` starts in `sortNames` (already A–Z). `nonLetter` is always the top
/// of the list. A letter no title starts with jumps to the next letter that has some (or the end of
/// the list), so every spot on the rail goes somewhere.
public func letterIndexOf(_ sortNames: [String]) -> LetterIndex {
    var firstIndex: [Character: Int] = [:]
    for (index, sortName) in sortNames.enumerated() {
        if let letter = letterOf(sortName), firstIndex[letter] == nil { firstIndex[letter] = index }
    }
    var letters: LetterIndex = [nonLetter: LetterStart(index: 0, hasItems: !sortNames.isEmpty)]
    var nextStart = max(sortNames.count - 1, 0)
    // From Z back to A: a letter without titles takes the start of the one after it.
    for letter in alphabet.reversed() {
        let start = firstIndex[letter]
        if let start { nextStart = start }
        letters[letter] = LetterStart(index: nextStart, hasItems: start != nil)
    }
    return letters
}

/// The letter `sortName` files under: its first letter without accents ("Élite" → E), or nil when
/// it isn't A–Z.
public func letterOf(_ sortName: String) -> Character? {
    guard let first = sortName.first,
        let plain = String(first).decomposedStringWithCanonicalMapping.unicodeScalars.first,
        let upper = String(plain).uppercased().first, alphabet.contains(upper)
    else { return nil }
    return upper
}
