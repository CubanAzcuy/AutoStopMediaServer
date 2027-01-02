import SafeDI
import SdkApi
import SwiftMultiplatformHttp

/// Headers that mean a request already says who it's from.
private let authHeaders = ["Authorization", "X-Plex-Token"]
/// The names a server's login goes by that the HTTP client doesn't know as one (`Authorization` it
/// does).
private let ownLoginHeaders = ["X-Plex-Token", "X-Emby-Token", "X-Emby-Authorization"]

extension HttpRequest {
    /// The request with its login staying at home: where it follows a redirect to another server,
    /// that one doesn't get it.
    public func keepingLoginAtHome() -> HttpRequest {
        var kept = self
        kept.privateHeaders += ownLoginHeaders
        return kept
    }
}

/// The signed-in server's sign-in headers, for requests whose sender doesn't add them itself
/// (pictures: their URLs never carry a token). Sign-in sets them, sign-out clears them. Ask again
/// for every address a request goes to (a redirect's too): the token never goes to another host.
@Instantiable
public final class ServerAuth: Instantiable, Sendable {
    private struct SignedInServer: Equatable, Sendable {
        var address: ServerOrigin
        var headers: [String: String]
    }

    private let signedInServer = StateHolder<SignedInServer?>(nil)

    public init() {}

    /// From now on requests to `baseUrl`'s scheme, host and port carry `headers`.
    public func signedIn(baseUrl: String, headers: [String: String]) {
        signedInServer.value = ServerOrigin(url: baseUrl)
            .map { SignedInServer(address: $0, headers: headers) }
    }

    public func signedOut() {
        signedInServer.value = nil
    }

    /// What a request to `url` with the headers `present` needs: nothing unless it goes to the
    /// signed-in server and has no auth header yet.
    public func headersFor(url: String, present: HttpHeaders = [:]) -> [String: String] {
        guard let server = signedInServer.value, ServerOrigin(url: url) == server.address,
            authHeaders.allSatisfy({ name in present[name] == nil })
        else { return [:] }
        return server.headers
    }

    /// `request` with those headers. One that gets a token doesn't follow redirects by itself,
    /// which would take the token along: whoever sends it asks again for the new address.
    public func signed(_ request: HttpRequest) -> HttpRequest {
        let headers = headersFor(url: request.url, present: request.headers)
        guard !headers.isEmpty else { return request }
        var signed = request
        for (name, value) in headers { signed.headers.add(name, value) }
        signed.followRedirects = false
        return signed
    }
}
