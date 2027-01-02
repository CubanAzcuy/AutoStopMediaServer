// swiftlint:disable force_unwrapping - browser built-ins: there, or the page cannot run
import JavaScriptKit

// The few things the shared code asks of a string that FoundationEssentials hasn't got, with
// Foundation's names, so that it reads the same on every platform.

/// The two of Foundation's sets that the app trims with.
public struct CharacterSet: Sendable {
    private let newlinesToo: Bool

    public static let whitespaces = CharacterSet(newlinesToo: false)
    public static let whitespacesAndNewlines = CharacterSet(newlinesToo: true)

    public func contains(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
            case 0x09: true
            case 0x0A...0x0D, 0x85, 0x2028, 0x2029: newlinesToo
            default: scalar.properties.generalCategory == .spaceSeparator
        }
    }
}

extension StringProtocol {
    /// Disfavoured: a module with screens also sees Foundation's, through the web UI, and the two
    /// would tie.
    @_disfavoredOverload
    public func trimmingCharacters(in set: CharacterSet) -> String {
        var scalars = Substring(self).unicodeScalars
        while let first = scalars.first, set.contains(first) { scalars.removeFirst() }
        while let last = scalars.last, set.contains(last) { scalars.removeLast() }
        return String(scalars)
    }
}

extension StringProtocol where Index == String.Index {
    /// Where `wanted` first is, by characters; nil when it isn't there or is empty. Of the options
    /// only `.caseInsensitive` counts.
    public func range(of wanted: String, options: String.CompareOptions = []) -> Range<
        String.Index
    >? {
        let folded = options.contains(.caseInsensitive)
        let needle = (folded ? wanted.lowercased() : wanted).map { $0 }
        guard !needle.isEmpty else { return nil }
        var start = startIndex
        while start < endIndex {
            var at = start
            var matched = 0
            while matched < needle.count, at < endIndex,
                (folded ? Character(self[at].lowercased()) : self[at]) == needle[matched]
            {
                formIndex(after: &at)
                matched += 1
            }
            if matched == needle.count { return start..<at }
            formIndex(after: &start)
        }
        return nil
    }
}

extension String {
    public func replacingOccurrences(of target: String, with replacement: String) -> String {
        replacing(target, with: replacement)
    }

    public func components(separatedBy separator: String) -> [String] {
        split(separator: separator, omittingEmptySubsequences: false).map { String($0) }
    }

    /// Unicode's NFD, as the browser makes it.
    public var decomposedStringWithCanonicalMapping: String {
        JSString(self).jsValue.object?.normalize!("NFD").string ?? self
    }
}
