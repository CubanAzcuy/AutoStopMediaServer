/// A server that answered: its name, version and the `baseUrl` that reached it.
public struct ServerInfo: Codable, Hashable, Sendable {
    public var name: String
    public var version: String?
    public var baseUrl: String

    public init(name: String, version: String?, baseUrl: String) {
        self.name = name
        self.version = version
        self.baseUrl = baseUrl
    }
}
