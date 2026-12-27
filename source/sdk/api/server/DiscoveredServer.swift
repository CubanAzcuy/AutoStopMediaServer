/// A server found on the local network. `address` is its base URL.
public struct DiscoveredServer: Hashable, Sendable {
    public var id: String
    public var name: String
    public var address: String

    public init(id: String, name: String, address: String) {
        self.id = id
        self.name = name
        self.address = address
    }
}
