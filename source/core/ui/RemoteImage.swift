import SwiftMultiplatform
import SwiftMultiplatformRuntime
import TileUI

/// A picture from an address (an avatar, a poster), loaded with Tile. A faint fill shows while it loads, and stays when `url` is nil or it
/// fails. Picture addresses carry no token: the shared HTTP client adds the signed-in server's headers.
@Composable
public func RemoteImage(_ url: String?, contentDescription: String?, modifier: Modifier = .empty, contentScale: ContentScale = .crop) {
    Box(modifier.background(Color(1, 1, 1, 0.12))) {
        if let url {
            AsyncImage(urlString: url, contentDescription: contentDescription, modifier: Modifier.empty.fillMaxSize(),
                       contentScale: contentScale)
        }
    }
}
