/// A server that can also be signed in to with a user's name and password (Jellyfin). A screen asks
/// the API it got for the kind of server:
///
///     if let passwords = api as? any PasswordSignIn { … }
public protocol PasswordSignIn: ServerApi {
    /// Signs in to `server`. A refusal is `ApiError.signInRejected`.
    func signIn(server: ServerInfo, name: String, password: String) async -> ApiResult<Session>
}
