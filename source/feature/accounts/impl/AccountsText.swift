import DataAccountApi
import SdkApi

/// The words the accounts list needs, the same as the Parental screens will use (Kotlin's
/// `ParentalText`).
enum AccountsText {
    static func ageLabel(_ maxAge: Int?) -> String {
        maxAge.map { "Up to age \($0)" } ?? "All ages"
    }

    static func lookLabel(_ look: SubAccountLook) -> String {
        switch look {
            case .full: "Full app"
            case .simple: "Simple"
            case .grid: "Poster grid"
        }
    }

    /// "Poster grid · Timed · Up to age 8".
    static func summary(_ account: SubAccount) -> String {
        [lookLabel(account.look), account.timed ? "Timed" : nil, ageLabel(account.maxAge)]
            .compactMap { $0 }.joined(separator: " · ")
    }

    static func lockedMessage(_ wait: Duration) -> String {
        let parts = (wait + .milliseconds(999)).components
        let seconds = parts.seconds
        let minutes = (seconds + 59) / 60
        let length =
            seconds < 60
            ? (seconds == 1 ? "1 second" : "\(seconds) seconds")
            : (minutes == 1 ? "1 minute" : "\(minutes) minutes")
        return "Too many tries. Wait \(length)."
    }

    static func timeLabel(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) minutes" }
        if minutes % 60 == 0 { return "\(minutes / 60) hour\(minutes > 60 ? "s" : "")" }
        return "\(minutes / 60) h \(minutes % 60) min"
    }
}
