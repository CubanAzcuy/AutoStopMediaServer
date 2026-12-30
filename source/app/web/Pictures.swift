import SdkSession
import SwiftMultiplatformHttp

/// A browser loads pictures itself, and there are no screens yet. Jellyfin's pictures are public; Plex's need the token in a header, which an
/// `<img>` can't send: that is the screens' to solve.
func installSignedPictures(_ serverAuth: ServerAuth, http: any HttpClient) {}
