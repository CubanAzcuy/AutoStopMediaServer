import CorePictures
import CorePicturesWeb
import SdkSession
import SwiftMultiplatformHttp

/// How much of the pictures' bytes is kept.
private let pictureCacheBytes = 32 * 1024 * 1024

/// Every picture of the app, had once and kept up to a limit. Screens ask it through `PictureSigning.source`.
@MainActor let pictureCache = PictureCache(fetcher: WebPictureFetcher(), limit: pictureCacheBytes)

/// Jellyfin's pictures are public, and asking without a header spares the browser a question to the server before each. Plex's need the token
/// in a header, which only `fetch` can send: no address carries it.
func installSignedPictures(_ serverAuth: ServerAuth, http: any HttpClient) {
    PictureSigning.install { url in serverAuth.headersFor(url: url).filter { $0.key.hasPrefix("X-Plex") } }
}
