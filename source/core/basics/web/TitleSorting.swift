// swiftlint:disable force_unwrapping - browser built-ins: there, or the page cannot run
import JavaScriptKit

/// The browser's comparison for the last locale asked for: making one is what costs.
private nonisolated(unsafe) var lastCollator: (locale: Locale, collator: JSObject)?

/// Whether `first` comes before `second` in a list of titles: in the user's language, ignoring case
/// and accents ("Élite" and "eXistenZ" are among the Es).
public func titleComesBefore(_ first: String, _ second: String, locale: Locale = .current) -> Bool {
    let collator = collator(for: locale)
    return collator.compare.function!(first, second).number! < 0
}

private func collator(for locale: Locale) -> JSObject {
    if let lastCollator, lastCollator.locale == locale { return lastCollator.collator }
    let options = JSObject.global.Object.function!.new()
    options.sensitivity = "base"
    let constructor = JSObject.global.Intl.object!.Collator.function!
    let collator = constructor.new(locale.identifier, options)
    lastCollator = (locale, collator)
    return collator
}
