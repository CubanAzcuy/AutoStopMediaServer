import Foundation

// Common Sense's review page addresses. In Kotlin these are in integrations/commonsense/api.

/// Where Common Sense's reviews are.
let commonSenseSite = "https://www.commonsensemedia.org"

/// The site's address without its "www.", as people type it.
private let bareHost = "commonsensemedia.org"

/// Apostrophes, which a slug drops ("Ocean's" → "oceans").
private let apostrophes: Set<Character> = ["'", "’", "‘", "ʼ"]

private let slugCharacters = Set("abcdefghijklmnopqrstuvwxyz0123456789")

/// The review page a title most likely has: its slug under movie-reviews or tv-reviews. A guess: Common Sense may use the US title, or add
/// "-0" for a second film of the same name.
func commonSenseReviewUrl(_ title: String, show: Bool) -> String {
    "\(commonSenseSite)/\(show ? "tv-reviews" : "movie-reviews")/\(commonSenseSlug(title))"
}

/// Common Sense's slug for a title: lower case, no accents or apostrophes, "&" as "and", anything else between words as one "-".
func commonSenseSlug(_ title: String) -> String {
    let unmarked = String(String.UnicodeScalarView(title.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
        $0.properties.generalCategory != .nonspacingMark
    }))
    let plain = String(unmarked.lowercased().filter { !apostrophes.contains($0) })
        .replacingOccurrences(of: "&", with: "and")
        .replacingOccurrences(of: "æ", with: "ae")
    return plain.split { !slugCharacters.contains($0) }.joined(separator: "-")
}

/// The review page address `typed` means: "https://" and "www." added when left out, the query and a last "/" dropped. Nil when it isn't a
/// Common Sense review page.
func normalizedReviewUrl(_ typed: String) -> String? {
    var address = typed.trimmingCharacters(in: .whitespacesAndNewlines)
    if let scheme = address.range(of: "://") {
        let name = address[..<scheme.lowerBound].lowercased()
        guard name == "https" || name == "http" else { return nil }
        address = String(address[scheme.upperBound...])
    }
    address = String(address.prefix { $0 != "?" && $0 != "#" })
    let typedHost = String(address.prefix { $0 != "/" })
    let host = typedHost.lowercased() == bareHost ? "www.\(bareHost)" : typedHost.lowercased()
    var path = String(address.dropFirst(typedHost.count))
    if path.hasSuffix("/") { path.removeLast() }
    let parts = path.split(separator: "/", omittingEmptySubsequences: false)
    guard host == "www.\(bareHost)", parts.count == 3, parts[0].isEmpty, parts[1] == "movie-reviews" || parts[1] == "tv-reviews",
          !parts[2].isEmpty, parts[2].allSatisfy({ slugCharacters.contains($0) || $0 == "-" }) else { return nil }
    return "https://\(host)\(path)"
}

/// Whether `url` is a Common Sense review page (worth reading), as typed (see `normalizedReviewUrl`).
func isCommonSenseReviewUrl(_ url: String) -> Bool { normalizedReviewUrl(url) != nil }
