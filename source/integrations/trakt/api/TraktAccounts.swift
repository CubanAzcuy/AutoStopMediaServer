import CoreStorageApi

/// Where an account's Trakt link stands.
public enum TraktLink: Equatable, Sendable {
    /// This build has no Trakt API app (local.properties trakt.clientId / trakt.clientSecret).
    case unavailable

    case notLinked

    /// Asking Trakt for a code.
    case starting

    /// Waiting for the user to enter `userCode` at `url` (on their phone).
    case waiting(userCode: String, url: String)

    /// Linked to the Trakt user `username`.
    case linked(username: String)

    /// Linking didn't work: `message` says why. Starting again is allowed.
    case failed(message: String)
}

/// Linking accounts to Trakt, on this TV. Every account links its own (a sub account's is linked by
/// the owner, from Parental controls). Linking runs in the app's scope: it carries on if the panel
/// that started it closes.
public protocol TraktAccounts: Sendable {
    /// `account`'s link, and every change to it.
    func link(account: AccountKey) -> AsyncStream<TraktLink>

    /// Starts linking `account`: `link` turns starting, then waiting with the code, then linked (or
    /// failed).
    func startLinking(account: AccountKey)

    /// Stops waiting for the code to be entered; back to how it was.
    func cancelLinking(account: AccountKey)

    /// Forgets `account`'s Trakt sign-in on this TV.
    func unlink(account: AccountKey) async throws
}
