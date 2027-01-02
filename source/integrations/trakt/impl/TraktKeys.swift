import SafeDI

/// The Trakt API app's client id (register one at trakt.tv/oauth/applications) and, for an older
/// app that has one, its secret. New Trakt apps get no secret: leave it empty. The app supplies
/// them (Kotlin: local.properties trakt.clientId / trakt.clientSecret); never in the repo. Without
/// an id the app says Trakt isn't set up.
public struct TraktKeys: Sendable {
    public var clientId: String
    public var clientSecret: String

    public init(clientId: String, clientSecret: String = "") {
        self.clientId = clientId
        self.clientSecret = clientSecret
    }
}
