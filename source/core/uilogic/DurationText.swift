/// "2h 10m", "54m"; nil when it's under a minute.
public func hoursAndMinutes(_ length: Duration) -> String? {
    let minutes = length.components.seconds / 60
    if minutes <= 0 { return nil }
    return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
}

/// A player's clock: "1:02:10", "7:05".
public func clock(_ length: Duration) -> String {
    let seconds = max(length.components.seconds, 0)
    let hours = seconds / 3600
    let minutes = seconds / 60 % 60
    let rest = twoDigits(seconds % 60)
    return hours > 0 ? "\(hours):\(twoDigits(minutes)):\(rest)" : "\(minutes):\(rest)"
}

private func twoDigits(_ value: Int64) -> String { value < 10 ? "0\(value)" : String(value) }
