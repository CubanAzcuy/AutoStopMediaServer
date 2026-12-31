/// "Tue 3 Mar 2026, 21:05".
public func dayAndTimeText(millis: Int64, locale: Locale, timeZone: TimeZone) -> String {
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.timeZone = timeZone
    formatter.dateFormat = "EEE d MMM yyyy, HH:mm"
    return formatter.string(from: Date(timeIntervalSince1970: Double(millis) / 1000))
}
