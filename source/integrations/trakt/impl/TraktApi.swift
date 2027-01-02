import DataLibraryApi

/// Trakt's HTTP API (`TraktClient`): device-code sign-in, scrobbling and watch history. Only
/// `DefaultTrakt` uses it; the rest of the app sees `TraktAccounts` and `TraktSync`. Every call
/// throws `TraktException` when Trakt can't be reached or says no (`CancellationError` when the
/// task is cancelled).
public protocol TraktApi: Sendable {
    /// Whether this build has a Trakt API app (its id and secret); without one nothing can sign in.
    var configured: Bool { get }

    /// Step 1 of sign-in. Show the user `TraktDeviceCode.userCode` at
    /// `TraktDeviceCode.verificationUrl`.
    func startDeviceAuth() async throws -> TraktDeviceCode

    /// Step 2: the tokens once the user has approved; nil while they haven't yet.
    /// `TraktException.slowDown`: poll less often.
    func pollDeviceAuth(code: TraktDeviceCode) async throws -> TraktTokens?

    /// New tokens from a `refreshToken`. `TraktException.revoked` when it no longer works.
    func refresh(refreshToken: String) async throws -> TraktTokens

    /// The signed-in Trakt user's name.
    func username(accessToken: String) async throws -> String

    /// Scrobble start / pause / stop. `progressPercent` is 0-100; stopping at 80%+ marks it
    /// watched.
    func scrobble(
        accessToken: String,
        action: ScrobbleAction,
        media: TraktMedia,
        progressPercent: Double,
    ) async throws

    /// Adds plays to the watch history (marked watched by hand).
    func addToHistory(accessToken: String, media: [TraktMedia]) async throws

    /// Takes them out of the watch history (marked unwatched by hand).
    func removeFromHistory(accessToken: String, media: [TraktMedia]) async throws

    /// Everything the user has watched: movies, and shows' episodes.
    func watched(accessToken: String) async throws -> TraktWatched
}
