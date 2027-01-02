import SwiftMultiplatformHttp

/// A server's address is saved as it is typed, and in a page a login follows no redirect. So the
/// app's calls follow none at all: an address that redirects fails at sign-in, where it can be
/// told, and not at the first call with a token.
private struct FinalAddressHttp: HttpClient {
    private let page = PlatformHttp()

    func exchange(_ request: HttpRequest) async throws -> HttpExchange {
        var direct = request
        direct.followRedirects = false
        return try await page.exchange(direct)
    }
}

func platformHttpClient() -> any HttpClient { FinalAddressHttp() }
