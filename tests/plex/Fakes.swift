import SdkApi
import SwiftMultiplatformHttp

@testable import SdkPlex

/// A Plex that answers by the request's path; a path it doesn't know is a 404.
func fakePlex(_ replies: [String: FakeHttp.Reply]) -> FakeHttp {
    FakeHttp { request in replies[pathOf(request.url)] ?? FakeHttp.Reply("", status: 404) }
}

/// "https://plex.tv/api/v2/pins?x=1" → "/api/v2/pins".
func pathOf(_ url: String) -> String {
    let afterScheme = url.split(separator: "?")[0].drop { $0 != ":" }.dropFirst(3)
    return String(afterScheme.drop { $0 != "/" })
}

func client(_ http: any HttpClient) -> PlexClient {
    PlexClient(plex: createPlex(httpClient: http))
}

let session = Session(
    baseUrl: "http://plex.example:32400",
    accessToken: "token-placeholder",
    user: nil,
)

/// What a sign-out callback was asked, from any thread.
actor Calls {
    private(set) var count = 0
    func add() { count += 1 }
}
