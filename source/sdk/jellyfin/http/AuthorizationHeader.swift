import SwiftMultiplatformHttp

/// The `Authorization` header Jellyfin knows a client by, as the Jellyfin Kotlin SDK's
/// `AuthorizationHeaderBuilder` made it: `MediaBrowser Client="…", Version="…", DeviceId="…",
/// Device="…", Token="…"`, the token left out before sign-in. The only place a token goes.
struct AuthorizationHeader: Sendable {
    private static let scheme = "MediaBrowser"

    let clientName: String
    let clientVersion: String
    let deviceId: String
    let deviceName: String

    func value(accessToken: String?) -> String {
        let parameters: [(String, String?)] = [
            ("Client", clientName), ("Version", clientVersion), ("DeviceId", deviceId),
            ("Device", deviceName),
            ("Token", accessToken),
        ]
        let written = parameters.compactMap { name, raw in
            raw.map { "\(name)=\"\(AuthorizationHeader.encode($0))\"" }
        }
        return "\(AuthorizationHeader.scheme) \(written.joined(separator: ", "))"
    }

    /// Trimmed, line ends as spaces, then escaped like a URL part with a space as "+".
    private static func encode(_ raw: String) -> String {
        let trimmed = String(
            raw.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed()
        )
        let oneLine = String(trimmed.map { $0.isNewline ? " " : $0 })
        return oneLine.split(separator: " ", omittingEmptySubsequences: false)
            .map { HttpUrl.escape(String($0)) }.joined(separator: "+")
    }
}
