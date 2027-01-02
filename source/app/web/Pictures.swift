import CorePictures
import SdkSession
import SwiftMultiplatformHttp

/// Jellyfin's pictures are public, and asking without a header spares the browser a question to the
/// server before each. Plex's need the token in a header, which only `fetch` can send: no address
/// carries it.
func installSignedPictures(_ serverAuth: ServerAuth, http: any HttpClient) {
    PictureSigning.install { url in
        serverAuth.headersFor(url: url).filter { $0.key.hasPrefix("X-Plex") }
    }
}
