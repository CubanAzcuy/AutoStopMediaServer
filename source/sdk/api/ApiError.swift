import _StringProcessing

/// Why a server API call failed. Same cases for every server (Jellyfin, Plex), so screens handle
/// errors once. `message` is a plain English description, fine for logs or a fallback. `cause` is
/// what the underlying error said, for logs.
public enum ApiError: Error, Hashable, Sendable {
    // --- before reaching the server ---

    /// A sign-in or session call was made before `connect()` succeeded. A bug in the caller.
    case notConnected
    /// The address couldn't be reached: wrong host/port, server off, or no network.
    case unreachable(address: String?, cause: String? = nil)
    /// The server took too long to answer.
    case timeout(cause: String? = nil)
    /// HTTPS failed: no HTTPS on that port, or a bad / self-signed certificate.
    case insecureConnection(cause: String? = nil)

    // --- the server answered, with an error ---

    /// 401: the token is missing, wrong or expired. Sign in again.
    case unauthorized
    /// 403: signed in, but this user may not do that.
    case forbidden
    /// 404, or the item/address isn't there. `what` says what was looked for, when known.
    case notFound(what: String? = nil)
    /// 5xx: the server itself failed.
    case serverError(status: Int)
    /// Any other non-2xx status.
    case httpStatus(status: Int)
    /// The reply wasn't what we expected (not a media server, or an unsupported version).
    case invalidResponse(cause: String? = nil)

    // --- sign-in ---

    /// Sign-in finished but gave no token: wrong PIN/password, or the code was rejected.
    case signInRejected(user: String? = nil)

    // --- anything else ---

    /// The server can't do this at all (e.g. favourites on Plex). `what` says what was asked for.
    case notSupported(what: String)
    case unknown(cause: String)

    public var message: String {
        switch self {
            case .notConnected: "Not connected to a server yet"
            case .unreachable(let address, _): "Couldn't reach \(address ?? "the server")"
            case .timeout: "The server took too long to respond"
            case .insecureConnection: "Couldn't make a secure connection"
            case .unauthorized: "Signed out — please sign in again"
            case .forbidden: "This account isn't allowed to do that"
            case .notFound(let what): "\(what ?? "That") wasn't found"
            case .serverError(let status): "The server had a problem (\(status))"
            case .httpStatus(let status): "The server returned \(status)"
            case .invalidResponse: "The server sent a reply we couldn't read"
            case .signInRejected(let user):
                user.map { "Couldn't sign in as \($0)" } ?? "Sign-in was rejected"
            case .notSupported(let what): "This server can't \(what)"
            case .unknown(let cause): cause.isEmpty ? "Something went wrong" : cause
        }
    }

    /// The error for an HTTP `status` outside 2xx.
    public static func fromStatus(_ status: Int, what: String? = nil) -> ApiError {
        switch status {
            case 401: .unauthorized
            case 403: .forbidden
            case 404: .notFound(what: what)
            case 500...599: .serverError(status: status)
            default: .httpStatus(status: status)
        }
    }

    /// The error for a parsing exception (or an `ApiError` that was thrown). Nil when it is
    /// neither. This module knows no HTTP client, so a server client maps its client's own errors
    /// first: a time-out to `.timeout`, and a network failure's words to `fromNetworkMessage`.
    public static func fromNetwork(_ error: any Error) -> ApiError? {
        if let apiError = error as? ApiError { return apiError }
        if error is DecodingError { return .invalidResponse(cause: String(describing: error)) }
        return nil
    }

    /// The error for a failed connection, from what the platform's networking said about it.
    public static func fromNetworkMessage(_ cause: String, address: String? = nil) -> ApiError {
        let words = cause.lowercased()
        let isSecurityFailure = secureConnectionWords.contains { words.contains($0) }
        return isSecurityFailure
            ? .insecureConnection(cause: cause) : .unreachable(address: address, cause: cause)
    }

    private static let secureConnectionWords = [
        "ssl", "tls", "certificate", "certpath", "trust anchor", "secure connection",
    ]
}
