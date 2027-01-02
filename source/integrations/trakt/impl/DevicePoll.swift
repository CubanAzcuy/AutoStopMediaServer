/// What Trakt's answer to a device-code poll means.
enum DevicePoll: Equatable {
    /// The answer carries the tokens.
    case approved

    /// The code hasn't been entered yet.
    case pending

    /// Polling too fast.
    case slowDown

    case failed(message: String)
}

/// Trakt's device flow, by HTTP status.
func devicePollOf(_ status: Int) -> DevicePoll {
    switch status {
        case 200: .approved
        case 400: .pending
        case 404: .failed(message: "Invalid device code")
        case 409: .failed(message: "Code already used")
        case 410: .failed(message: "Code expired, start sign-in again")
        case 403, 418: .failed(message: "Access denied by user")
        case 429: .slowDown
        default: .failed(message: "Trakt returned \(status) while polling")
    }
}
