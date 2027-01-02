// swiftlint:disable force_unwrapping - browser built-ins: there, or the page cannot run
import JavaScriptKit

/// The part of Foundation's `Locale` the shared code uses, from the browser.
public struct Locale: Hashable, Sendable {
    /// A language tag ("en-US").
    public let identifier: String

    public init(identifier: String) {
        self.identifier =
            identifier.split(separator: "@").first.map { String($0.map { $0 == "_" ? "-" : $0 }) }
            ?? "en"
    }

    /// The first language the browser asks for.
    public static var current: Locale {
        Locale(identifier: JSObject.global.navigator.object?.language.string ?? "en")
    }

    /// "fr" → "French", in this locale's language. Nil for a code the browser doesn't know.
    public func localizedString(forLanguageCode code: String) -> String? {
        let options = JSObject.global.Object.function!.new()
        options.type = "language"
        options.fallback = "none"
        // A code the browser can't read throws.
        guard let constructor = JSObject.global.Intl.object!.DisplayNames.function,
            let names = try? constructor.throws.new(identifier, options),
            let name = try? names.throwing.of!(code)
        else { return nil }
        return name.string
    }
}
