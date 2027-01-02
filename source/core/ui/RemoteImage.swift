import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import TileCore
import TileUI

/// Memory for the decoded pictures of `rememberRemoteBitmap`: 24 MB, the least recently used go
/// first.
private let decodedCacheBytes = 24 * 1024 * 1024

/// Pictures already decoded, by address and size. A list item that scrolls away forgets its
/// picture; coming back, it draws this copy at once instead of starting blank. Used on the main
/// thread.
private nonisolated(unsafe) var decodedPictures = SizedCache<ImageBitmap>(
    maxCost: decodedCacheBytes
)

/// Lets go of the decoded pictures, when memory is short.
public func clearDecodedPictures() { decodedPictures.removeAll() }

/// A picture from an address (an avatar, a poster), loaded with Tile. `fill` (a faint white, unless
/// told otherwise) shows while it loads, and stays when `url` is nil or it fails; nil: nothing, for
/// what is already drawn behind it to show. Picture addresses carry no token: the shared HTTP
/// client adds the signed-in server's headers.
@Composable
public func RemoteImage(
    _ url: String?,
    contentDescription: String?,
    modifier: Modifier = .empty,
    contentScale: ContentScale = .crop,
    fill: Color? = Color(1, 1, 1, 0.12),
) {
    // Made once per fill: a new one on every recomposition would load again.
    let waiting = remember(fill ?? .transparent) { fill.map { ColorPainter($0) } }
    // Under a picture there is no fill: it would be drawn over in every frame.
    Box(modifier.background(url == nil ? fill ?? .transparent : .transparent)) {
        if let url {
            AsyncImage(
                urlString: url,
                contentDescription: contentDescription,
                placeholder: waiting,
                error: waiting,
                modifier: Modifier.empty.fillMaxSize(),
                contentScale: contentScale,
            )
        }
    }
}

/// The picture at `url` as pixels, decoded at most `width` by `height`: for code that needs the
/// pixels, such as glass that blurs a copy of it (`forGlass`: what glass takes of it is read too,
/// away from the main thread). Nil while it loads, when `url` is nil and when it fails; one decoded
/// before is there at once.
@Composable
public func rememberRemoteBitmap(_ url: String?, width: Int, height: Int, forGlass: Bool = false)
    -> ImageBitmap?
{
    let key = url.map { "\($0)@\(width)x\(height)" }
    // Kept with its address, so a reused card never shows the one before's for a frame.
    let loaded = remember(key ?? "") { mutableStateOf(key.flatMap { decodedPictures[$0] }) }
    // No effect without an address: cards ask with none where glass blurs live, and would each
    // start a task as they scroll in.
    if let url, let key {
        LaunchedEffect(key) { _ in
            guard loaded.value == nil else { return }
            let request = ImageRequest(urlString: url).resized(.fixed(width, height))
            guard
                let bitmap = await SingletonImageLoader.get().execute(request).success?.image
                    .toSwiftMultiplatformBitmap()
            else { return }
            if forGlass { _ = await GlassBackground.prepare(bitmap) }
            decodedPictures.insert(bitmap, for: key, cost: bitmap.width * bitmap.height * 4)
            loaded.value = bitmap
        }
    }
    return loaded.value
}
