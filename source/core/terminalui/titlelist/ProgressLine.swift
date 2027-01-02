/// "42% watched", with a bar.
public func progressLine(_ part: Double) -> String {
    let percent = Int((min(max(part, 0), 1) * 100).rounded())
    let filled = percent / 10
    return String(repeating: "▓", count: filled) + String(repeating: "░", count: 10 - filled)
        + " \(percent)% watched"
}
