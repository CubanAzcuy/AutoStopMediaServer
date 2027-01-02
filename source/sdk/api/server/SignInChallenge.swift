/// A sign-in in progress. `code` is shown to the user; `url` is where they enter it (e.g. for a QR
/// code), or nil. `pollId` is opaque. `serverUrl` is the server being signed in to (polling goes
/// there), or nil for an account sign-in.
public struct SignInChallenge: Hashable, Sendable {
    public var code: String
    public var pollId: String
    public var url: String?
    public var serverUrl: String?

    public init(code: String, pollId: String, url: String? = nil, serverUrl: String? = nil) {
        self.code = code
        self.pollId = pollId
        self.url = url
        self.serverUrl = serverUrl
    }
}
