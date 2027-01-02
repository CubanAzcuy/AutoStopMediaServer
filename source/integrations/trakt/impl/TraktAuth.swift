/// Returned by the device-code step. Show `userCode` and `verificationUrl` to the user.
public struct TraktDeviceCode: Equatable, Sendable {
    public var deviceCode: String
    public var userCode: String
    public var verificationUrl: String
    public var intervalSeconds: Int
    public var expiresInSeconds: Int

    public init(
        deviceCode: String,
        userCode: String,
        verificationUrl: String,
        intervalSeconds: Int,
        expiresInSeconds: Int,
    ) {
        self.deviceCode = deviceCode
        self.userCode = userCode
        self.verificationUrl = verificationUrl
        self.intervalSeconds = intervalSeconds
        self.expiresInSeconds = expiresInSeconds
    }
}

/// A Trakt sign-in's tokens; the access token runs out after `expiresInSeconds`.
public struct TraktTokens: Equatable, Sendable {
    public var accessToken: String
    public var refreshToken: String
    public var expiresInSeconds: Int64

    public init(accessToken: String, refreshToken: String, expiresInSeconds: Int64) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresInSeconds = expiresInSeconds
    }
}

public enum TraktException: Error, Equatable, Sendable {
    /// Trakt couldn't be reached, or said no.
    case failed(String)

    /// Device-code polling is too fast: wait longer between polls.
    case slowDown

    /// The refresh token no longer works (access was revoked): only linking again helps.
    case revoked

    public var message: String {
        switch self {
            case .failed(let message): message
            case .slowDown: "Trakt asked to slow down"
            case .revoked: "Trakt access was revoked"
        }
    }
}
