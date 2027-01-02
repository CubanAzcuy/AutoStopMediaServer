import CoreBasics
import _StringProcessing

// Turning what someone said ("the one where Matt Damon grows potatoes on Mars") into a title the
// server's search finds: the model names it, and the answer is read back here.

/// At most this many guesses are searched.
public let maxGuesses = 5

/// How a model talks before (or instead of) its list.
private let chatterOpening =
    // swiftlint:disable:next line_length - one regular expression
    #"^(sure[,!.]|okay[,!.]|here (is|are)\b|here's (a|an|some|my|the)\b|i think[,:]?\s+(it|this|that|these|the)\b)"#
/// "The Martian (2015)", with any "Title:", quotes or ** around it.
private let titleAndYear = #"^(.+?)\s*\((\d{4})\)"#
private let label = #"^(title|movie|show|answer)\s*:\s*"#
/// "1. ", "2) ", "- " in front of a list line.
private let listNumber = #"^(\d+[.)]|[-•*])\s+"#
private let decoration: Set<Character> = ["*", "\"", "'", "`", "“", "”", "‘", "’", " "]
/// Markdown bold, underline and code marks (a single * can be part of a title: M*A*S*H).
private let emphasis = #"\*\*|__|`"#
private let year = #"\(\d{4}\)"#
/// A sentence with more words than this and no year is talk, not a title.
private let longestUndatedSentence = 6

/// The model's answer: the `title` to search for, and its `year` when it gave one.
public struct TitleGuess: Equatable, Sendable, CustomStringConvertible {
    public var title: String
    public var year: Int?

    public init(title: String, year: Int?) {
        self.title = title
        self.year = year
    }

    public var description: String { year.map { "\(title) (\($0))" } ?? title }
}

/// The instruction for the model: its `maxGuesses` likeliest movies or shows for `info`, one per
/// line as name and year. A worked example first: tried on the real model, a 1B model only told the
/// format repeated the description back as a "title"; one guess alone was often wrong.
public func titlePrompt(_ info: String) -> String {
    """
    Name the \(maxGuesses) movies or TV shows that best match the description, most likely first, \
    the\u{20}
    """
        + "way Jellyfin and Plex can find them in a search. One per line, as: Title (Year)\n\n"
        + "Description: a hacker learns reality is a simulation run by machines\nAnswer:\n"
            + """
            The Matrix (1999)\nThe Thirteenth Floor (1999)\nDark City (1998)\neXistenZ \
            (1999)\nInception (2010)\n\n
            """
        + "Description: \(info.trimmingCharacters(in: .whitespacesAndNewlines))\nAnswer:\n"
}

/// Each line of the model's `answer` that names a title, in its order, once each, at most
/// `maxGuesses`.
public func parseTitleGuesses(_ answer: String) -> [TitleGuess] {
    var seen = Set<String>()
    let guesses = answer.split(whereSeparator: \.isNewline)
        .compactMap { parseTitleGuess(String($0)) }
        .filter { seen.insert($0.title.lowercased()).inserted }
    return Array(guesses.prefix(maxGuesses))
}

/// The title (and year) in one line of the model's answer ("1. **Con Air (1997)**"); nil when
/// there's none.
public func parseTitleGuess(_ line: String) -> TitleGuess? {
    let unmarked = removingItalics(
        removing(emphasis, from: line.trimmingCharacters(in: .whitespaces))
            .trimmingCharacters(in: .whitespaces)
    )
    let trimmed = removing(listNumber, from: unmarked)
    if trimmed.isEmpty { return nil }
    let cleaned = undecorated(removing(label, from: undecorated(trimmed)))
    // "Here are 5 movies:" introduces the list; it isn't a title.
    if cleaned.hasSuffix(":") || isChatter(cleaned) { return nil }
    let dated = firstMatch(titleAndYear, in: cleaned)
    let title = undecorated(dated?[1] ?? cleaned)
    if title.isEmpty { return nil }
    return TitleGuess(title: title, year: dated.flatMap { Int($0[2]) })
}

/// "Sure, here are some guesses.": talk around the list. A line with a year is a title.
private func isChatter(_ line: String) -> Bool {
    if firstMatch(year, in: line) != nil { return false }
    return firstMatch(chatterOpening, in: line) != nil
        || (line.hasSuffix(".") && line.split(separator: " ").count > longestUndatedSentence)
}

private func undecorated(_ text: String) -> String {
    String(
        text.drop(while: decoration.contains).reversed().drop(while: decoration.contains).reversed()
    )
}

/// Without a single * opening or closing the line (italics).
private func removingItalics(_ line: String) -> String {
    var text = Substring(line)
    if text.first == "*", text.dropFirst().first?.isWhitespace == false { text.removeFirst() }
    if text.last == "*", text.dropLast().last?.isWhitespace == false { text.removeLast() }
    return String(text)
}

private func removing(_ pattern: String, from text: String) -> String {
    guard let expression = expression(pattern) else { return text }
    return String(text.replacing(expression, with: ""))
}

/// The first match of `pattern` in `text`: the whole match, then each group.
private func firstMatch(_ pattern: String, in text: String) -> [String]? {
    guard let match = try? expression(pattern)?.firstMatch(in: text) else { return nil }
    return (0..<match.output.count)
        .map { group in match.output[group].substring.map(String.init) ?? "" }
}

/// `pattern`, ignoring case, matching by Unicode scalar as ICU's expressions do.
private func expression(_ pattern: String) -> Regex<AnyRegexOutput>? {
    try? Regex(pattern).ignoresCase().matchingSemantics(.unicodeScalar).wordBoundaryKind(.simple)
}
