import SwiftMultiplatform
import SwiftMultiplatformRuntime
import TileCore
import TileUI

/// A picture from an address (an avatar, a poster), loaded with Tile. `fill` (a faint white, unless told otherwise) shows while it loads,
/// and stays when `url` is nil or it fails; nil: nothing, for what is already drawn behind it to show. Picture addresses carry no token: the shared HTTP client adds the signed-in server's headers.
@Composable
public func RemoteImage(_ url: String?, contentDescription: String?, modifier: Modifier = .empty, contentScale: ContentScale = .crop,
                        fill: Color? = Color(1, 1, 1, 0.12)) {
    Box(modifier.background(fill ?? .transparent)) {
        if let url {
            AsyncImage(urlString: url, contentDescription: contentDescription, modifier: Modifier.empty.fillMaxSize(),
                       contentScale: contentScale)
        }
    }
}

/// The picture at `url` as pixels, decoded at most `width` by `height`: for code that needs the pixels, such as glass that blurs a copy of
/// it. Nil while it loads, when `url` is nil and when it fails.
@Composable
public func rememberRemoteBitmap(_ url: String?, width: Int, height: Int) -> ImageBitmap? {
    // Kept with its address, so a reused card never shows the one before's for a frame.
    let loaded = remember(url ?? "") { mutableStateOf(nil as ImageBitmap?) }
    LaunchedEffect(url ?? "") { _ in
        guard let url, loaded.value == nil else { return }
        let request = ImageRequest(urlString: url).resized(.fixed(width, height))
        loaded.value = await SingletonImageLoader.get().execute(request).success?.image.toSwiftMultiplatformBitmap()
    }
    return loaded.value
}
