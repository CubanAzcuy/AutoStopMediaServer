// The browser's stand-in for Tile's composables. The package's compiler flags read `import TileUI`
// as this module.
import CorePictures
import CorePicturesWeb
import SwiftMultiplatform
import SwiftMultiplatformRuntime
@_exported import TileCore

/// A picture from an address, with what shows while it loads and when it fails.
/// composelint:ignore ParameterOrder - TileUI's order, which the callers write
@Composable
public func AsyncImage(
    urlString: String,
    contentDescription: String?,
    modifier: Modifier = .empty,
    placeholder: Painter?,
    error: Painter?,
    contentScale: ContentScale = .fit,
) {
    Box(modifier) {
        key(urlString) {
            LoadingPicture(
                urlString,
                contentDescription,
                placeholder: placeholder,
                error: error,
                contentScale: contentScale,
            )
        }
    }
}

@Composable
private func LoadingPicture(
    _ url: String,
    _ contentDescription: String?,
    placeholder: Painter?,
    error: Painter?,
    contentScale: ContentScale,
) {
    let state = remember { mutableStateOf(AsyncImageLoadState.loading) }
    let source = PictureSigning.source(url)
    // Where the page shows it from: the address itself, or what the cache made of a picture that
    // needs a header.
    let shown = remember { mutableStateOf(source.headers.isEmpty ? url : "") }
    DisposableEffect(source) {
        guard !source.headers.isEmpty else { return {} }
        let loading = Task { @MainActor in
            do {
                shown.value = try await pictureCache.take(source).address
                if Task.isCancelled { pictureCache.giveBack(source) }
            } catch {
                if !Task.isCancelled { state.value = .error }
            }
        }
        return {
            loading.cancel()
            MainActor.assumeIsolated {
                if !shown.value.isEmpty { pictureCache.giveBack(source) }
            }
        }
    }
    // This box stays, so that nothing moves the picture on the page when what was behind it goes.
    Box(Modifier.empty.matchParentSize()) {
        if let behind = state.value == .error ? error : state.value == .loading ? placeholder : nil
        {
            Image(
                painter: behind,
                contentDescription: nil,
                modifier: Modifier.empty.matchParentSize(),
            )
        }
    }
    if !shown.value.isEmpty {
        AsyncImage(
            urlString: shown.value,
            contentDescription: contentDescription,
            modifier: Modifier.empty.matchParentSize(),
            onState: { state.value = $0 },
            contentScale: contentScale,
        )
    }
}

/// A picture that is being decoded: `currentPainter` has it once it can be drawn.
public struct AsyncImagePainter {
    public let currentPainter: MutableState<Painter?>
}

@Composable
public func rememberAsyncImagePainter(request: ImageRequest) -> AsyncImagePainter {
    let painter = remember(request.urlString) { mutableStateOf(nil as Painter?) }
    LaunchedEffect(request.urlString) { _ in
        guard
            let bitmap = await SingletonImageLoader.get().execute(request).success?.image
                .toSwiftMultiplatformBitmap()
        else { return }
        painter.value = BitmapPainter(bitmap)
    }
    return AsyncImagePainter(currentPainter: painter)
}

/// Tile's painter is a Painter itself; this one holds it, and `Image` takes it as it is once the
/// picture is there.
@Composable
public func Image(
    painter: AsyncImagePainter,
    contentDescription: String?,
    modifier: Modifier = .empty,
    contentScale: ContentScale = .fit,
) {
    if let shown = painter.currentPainter.value {
        Image(
            painter: shown,
            contentDescription: contentDescription,
            modifier: modifier,
            contentScale: contentScale,
        )
    }
}
