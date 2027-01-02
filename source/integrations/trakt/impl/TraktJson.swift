// Trakt's JSON (snake_case). Nils are left out when sent: an app without a client secret (new Trakt
// apps get none) sends only its client id.

struct DeviceCodeRequest: Encodable {
    let clientId: String

    enum CodingKeys: String, CodingKey { case clientId = "client_id" }
}

struct DeviceTokenRequest: Encodable {
    let code: String
    let clientId: String
    let clientSecret: String?

    enum CodingKeys: String, CodingKey {
        case code
        case clientId = "client_id"
        case clientSecret = "client_secret"
    }
}

struct RefreshRequest: Encodable {
    let refreshToken: String
    let clientId: String
    let clientSecret: String?
    var grantType = "refresh_token"

    enum CodingKeys: String, CodingKey {
        case refreshToken = "refresh_token"
        case clientId = "client_id"
        case clientSecret = "client_secret"
        case grantType = "grant_type"
    }
}

struct DeviceCodeResponse: Decodable {
    let deviceCode: String
    let userCode: String
    let verificationUrl: String
    let expiresIn: Int
    let interval: Int

    enum CodingKeys: String, CodingKey {
        case deviceCode = "device_code"
        case userCode = "user_code"
        case verificationUrl = "verification_url"
        case expiresIn = "expires_in"
        case interval
    }
}

struct TokenResponse: Decodable {
    let accessToken: String
    let refreshToken: String
    let expiresIn: Int64

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
    }
}

struct SettingsResponse: Decodable {
    let user: SettingsUser
}

struct SettingsUser: Decodable {
    let username: String
}

struct IdsJson: Codable {
    var tmdb: Int?
    var imdb: String?
    var tvdb: Int?
}

struct RefJson: Codable {
    let ids: IdsJson
}

struct EpisodeNumberJson: Encodable {
    let season: Int
    let number: Int
}

struct ScrobbleBody: Encodable {
    var movie: RefJson?
    var show: RefJson?
    var episode: EpisodeNumberJson?
    let progress: Double
}

struct EpisodeRefJson: Codable {
    let number: Int
}

struct SeasonRefJson: Codable {
    let number: Int
    let episodes: [EpisodeRefJson]
}

struct ShowRefJson: Encodable {
    let ids: IdsJson
    let seasons: [SeasonRefJson]
}

struct HistoryBody: Encodable {
    var movies: [RefJson] = []
    var shows: [ShowRefJson] = []
}

struct WatchedMovieJson: Decodable {
    let movie: RefJson
}

struct WatchedShowJson: Decodable {
    let show: RefJson
    var seasons: [SeasonRefJson]?
}
