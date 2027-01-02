// swiftlint:disable force_unwrapping - browser built-ins: there, or the page cannot run
import JavaScriptKit

/// "Tue, Mar 3, 2026, 21:05", as the browser writes it in `locale`.
public func dayAndTimeText(millis: Int64, locale: Locale, timeZone: TimeZone) -> String {
    let options = JSObject.global.Object.function!.new()
    options.weekday = "short"
    options.day = "numeric"
    options.month = "short"
    options.year = "numeric"
    options.hour = "2-digit"
    options.minute = "2-digit"
    options.hourCycle = "h23"
    let format = JSObject.global.Intl.object!.DateTimeFormat.function!
        .new(locale.identifier, options)
    return format.format.function!(this: format, Double(millis)).string!
}
