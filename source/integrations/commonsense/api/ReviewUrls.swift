import CoreBasics

/// Where Common Sense's reviews are.
public let commonSenseSite = "https://www.commonsensemedia.org"

/// The site's address without its "www.", as people type it.
private let bareHost = "commonsensemedia.org"

/// Apostrophes, which a slug drops ("Ocean's" → "oceans").
private let apostrophes: Set<Unicode.Scalar> = ["'", "’", "‘", "ʼ"]

private let slugCharacters: Set<Character> = Set("abcdefghijklmnopqrstuvwxyz0123456789")

private let reviewPagePrefixes = [
    "\(commonSenseSite)/movie-reviews/", "\(commonSenseSite)/tv-reviews/",
]

/// The review page a title most likely has: its slug under movie-reviews or tv-reviews. A guess:
/// Common Sense may use the US title, or add "-0" for a second film of the same name.
public func commonSenseReviewUrl(_ title: String, show: Bool) -> String {
    "\(commonSenseSite)/\(show ? "tv-reviews" : "movie-reviews")/\(commonSenseSlug(title))"
}

/// Common Sense's slug for a title: lower case, no accents or apostrophes, "&" as "and", anything
/// else between words as one "-".
public func commonSenseSlug(_ title: String) -> String {
    var unaccented = String.UnicodeScalarView()
    for scalar in title.decomposedStringWithCanonicalMapping.unicodeScalars
    where scalar.properties.generalCategory != .nonspacingMark && !apostrophes.contains(scalar) {
        unaccented.append(scalar)
    }
    let words = String(unaccented).lowercased()
        .replacingOccurrences(of: "&", with: "and")
        .replacingOccurrences(of: "æ", with: "ae")
    return words.split { !slugCharacters.contains($0) }.joined(separator: "-")
}

/// The review page address `typed` means: "https://" and "www." added when left out, the query and
/// a last "/" dropped. Nil when it isn't a Common Sense review page.
public func normalizedReviewUrl(_ typed: String) -> String? {
    var address = Substring(typed.trimmingCharacters(in: .whitespacesAndNewlines))
    if let schemeEnd = address.range(of: "://") {
        let scheme = address[..<schemeEnd.lowerBound].lowercased()
        guard scheme == "https" || scheme == "http" else { return nil }
        address = address[schemeEnd.upperBound...]
    }
    address = address.prefix { $0 != "?" && $0 != "#" }
    let typedHost = address.prefix { $0 != "/" }
    var host = typedHost.lowercased()
    if host == bareHost { host = "www.\(bareHost)" }
    var path = address.dropFirst(typedHost.count)
    if path.hasSuffix("/") { path = path.dropLast() }
    let url = "https://\(host)\(path)"
    let isReview = reviewPagePrefixes.contains { prefix in
        url.hasPrefix(prefix) && url.count > prefix.count
            && url.dropFirst(prefix.count).allSatisfy { slugCharacters.contains($0) || $0 == "-" }
    }
    return isReview ? url : nil
}

/// Whether `url` is a Common Sense review page (worth reading), as typed (see
/// `normalizedReviewUrl`).
public func isCommonSenseReviewUrl(_ url: String) -> Bool { normalizedReviewUrl(url) != nil }
