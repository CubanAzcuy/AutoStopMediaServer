import SwiftMultiplatformNavigation

/// Adding a server, start to finish on one screen: pick Jellyfin or Plex, type its address, then
/// sign in.
///
/// With `baseUrl` (a saved server's address) it adds a **user** to that server instead, opening
/// straight on its sign-in. Back from there leaves the screen.
public struct ServerAdd: NavKey {
    public var baseUrl: String?
    public init(baseUrl: String? = nil) { self.baseUrl = baseUrl }
}
