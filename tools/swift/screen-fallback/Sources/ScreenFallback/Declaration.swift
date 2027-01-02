/// A function's declaration, as much of it as a chooser needs to stand in for it.
struct Declaration: Equatable {
    /// The attributes and modifiers before `func`: "@Composable\npublic ".
    var prefix: String
    /// Between the parentheses, as written.
    var parameters: String
    /// After the parentheses and before the body: " -> Int", or "".
    var tail: String

    /// The same with spaces, line ends and a last comma evened out, to compare two.
    var normalized: [String] {
        let list = topLevelParts(of: parameters, separatedBy: ",").map(evened)
        return [evened(prefix), list.joined(separator: ", "), evened(tail)]
    }

    private func evened(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The arguments that pass every parameter on: "left: left, right, &count".
    var arguments: String {
        topLevelParts(of: parameters, separatedBy: ",")
            .map { parameter in
                let halves = topLevelParts(of: parameter, separatedBy: ":")
                let words = halves[0].split(whereSeparator: \.isWhitespace).map(String.init)
                guard let label = words.first, let name = words.last else { return "" }
                let value =
                    halves.count > 1
                        && halves[1].split(whereSeparator: \.isWhitespace).first == "inout"
                    ? "&" + name : name
                return label == "_" ? value : "\(label): \(value)"
            }
            .filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// `text` cut at each `separator` that is not inside brackets of any kind. The arrow of a function
/// type is not a bracket.
func topLevelParts(of text: String, separatedBy separator: Character) -> [String] {
    var parts = [""]
    var depth = 0
    var before: Character = " "
    for character in text {
        switch character {
            case "(", "[", "<", "{": depth += 1
            case ")", "]", "}": depth -= 1
            case ">": if before != "-" { depth -= 1 }
            default: break
        }
        if character == separator, depth == 0 {
            parts.append("")
        } else {
            parts[parts.count - 1].append(character)
        }
        before = character
    }
    return parts.filter { !$0.allSatisfy(\.isWhitespace) }
}

/// The declaration of the function `name` in a file's text; nil when the file has none, or one this
/// cannot stand in for (generic).
func declaration(of name: String, in text: String) -> Declaration? {
    guard let opening = text.range(of: "func \(name)(") else { return nil }
    var depth = 1
    var end = opening.upperBound
    while end < text.endIndex, depth > 0 {
        if "([{".contains(text[end]) { depth += 1 }
        if ")]}".contains(text[end]) { depth -= 1 }
        end = text.index(after: end)
    }
    guard depth == 0, let body = text[end...].firstIndex(of: "{") else { return nil }
    return Declaration(
        prefix: prefix(before: opening.lowerBound, in: text),
        parameters: String(text[opening.upperBound..<text.index(before: end)]),
        tail: String(text[end..<body]).trimmingTrailingSpace(),
    )
}

/// The modifiers on the line of `func`, and the attribute lines right above it.
private func prefix(before start: String.Index, in text: String) -> String {
    let lineStart = text[..<start].lastIndex(of: "\n").map(text.index(after:)) ?? text.startIndex
    var found = String(text[lineStart..<start]).drop(while: \.isWhitespace).description
    var above = text[..<lineStart].split(separator: "\n", omittingEmptySubsequences: false)
        .dropLast()
    while let line = above.last, line.drop(while: \.isWhitespace).hasPrefix("@") {
        found = line.drop(while: \.isWhitespace) + "\n" + found
        above = above.dropLast()
    }
    return found
}

extension String {
    func trimmingTrailingSpace() -> String {
        var kept = self
        while kept.last?.isWhitespace == true { kept.removeLast() }
        return kept
    }
}
