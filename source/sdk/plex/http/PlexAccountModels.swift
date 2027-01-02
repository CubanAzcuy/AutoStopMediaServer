// Signing in to Plex: the PIN, the account and its servers.

struct PlexPin: Decodable, Equatable, Sendable {
    var id: Int64
    @PlexDefault var code: String = ""
    var authToken: String?
}

/// The plex.tv account a token belongs to.
struct PlexAccount: Decodable, Equatable, Sendable {
    var id: Int64
    var username: String?
    var title: String?
    /// Avatar: a full https URL on plex.tv, no token needed.
    var thumb: String?
}

/// Something on the plex.tv account (a server, a player, …). Servers have "server" in `provides`.
/// `accessToken` is the token for this server: the account's own for owned servers, a separate one
/// for servers shared with the account.
struct PlexResource: Decodable, Equatable, Sendable {
    @PlexDefault var name: String = ""
    @PlexDefault var clientIdentifier: String = ""
    var provides: String?
    @PlexBoolean var owned: Bool = false
    var accessToken: String?
    var productVersion: String?
    var connections: [PlexConnection]?

    var isServer: Bool { (provides ?? "").split(separator: ",").contains("server") }
}

/// One way to reach a resource. `uri` is the address to use (often an https `*.plex.direct` name);
/// `address` and `port` are the raw IP and port. `local` = same network; `relay` = through Plex's
/// relay (slow, capped).
struct PlexConnection: Decodable, Equatable, Sendable {
    var `protocol`: String = "http"
    var address: String = ""
    var port: Int = 32400
    var uri: String = ""
    @PlexBoolean var local: Bool = false
    @PlexBoolean var relay: Bool = false

    enum CodingKeys: String, CodingKey {
        case `protocol`, address, port, uri, local, relay
    }
}

extension PlexConnection {
    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        `protocol` = try fields.decodeIfPresent(String.self, forKey: .protocol) ?? "http"
        address = try fields.decodeIfPresent(String.self, forKey: .address) ?? ""
        port = try fields.decodeIfPresent(Int.self, forKey: .port) ?? 32400
        uri = try fields.decodeIfPresent(String.self, forKey: .uri) ?? ""
        _local = try fields.decode(PlexBoolean.self, forKey: .local)
        _relay = try fields.decode(PlexBoolean.self, forKey: .relay)
    }

    init(
        address: String = "",
        port: Int = 32400,
        uri: String = "",
        local: Bool = false,
        relay: Bool = false,
    ) {
        self.address = address
        self.port = port
        self.uri = uri
        self.local = local
        self.relay = relay
    }
}
