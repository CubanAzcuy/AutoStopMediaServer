/// A user (profile) on a server. `imageUrl` is their avatar, ready to load (no extra headers), or
/// nil if they haven't set one. `requiresPin`: switching to them needs a PIN or password.
public struct UserProfile: Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var requiresPin: Bool
    public var imageUrl: String?

    public init(id: String, name: String, requiresPin: Bool, imageUrl: String? = nil) {
        self.id = id
        self.name = name
        self.requiresPin = requiresPin
        self.imageUrl = imageUrl
    }
}
