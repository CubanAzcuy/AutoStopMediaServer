// What the server sends and is sent: only the fields the app reads, keys as Jellyfin writes them. Every answer's field may be left out. Values
// that are enums in the server's API stay strings, so a new one can't break a whole reply.

struct PublicSystemInfo: Decodable, Sendable {
    var serverName: String?
    var version: String?

    enum CodingKeys: String, CodingKey {
        case serverName = "ServerName", version = "Version"
    }
}

struct AuthenticateUserByName: Encodable, Sendable {
    var username: String
    var password: String

    enum CodingKeys: String, CodingKey {
        case username = "Username", password = "Pw"
    }
}

struct QuickConnectDto: Encodable, Sendable {
    var secret: String

    enum CodingKeys: String, CodingKey {
        case secret = "Secret"
    }
}

struct QuickConnectResult: Decodable, Sendable {
    var authenticated: Bool?
    var code: String?
    var secret: String?

    enum CodingKeys: String, CodingKey {
        case authenticated = "Authenticated", code = "Code", secret = "Secret"
    }
}

struct AuthenticationResult: Decodable, Sendable {
    var user: UserDto?
    var accessToken: String?

    enum CodingKeys: String, CodingKey {
        case user = "User", accessToken = "AccessToken"
    }
}

struct UserDto: Decodable, Sendable {
    var id: String?
    var name: String?
    var hasPassword: Bool?
    var primaryImageTag: String?

    enum CodingKeys: String, CodingKey {
        case id = "Id", name = "Name", hasPassword = "HasPassword", primaryImageTag = "PrimaryImageTag"
    }
}
