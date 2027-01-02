// The browser's stand-in for Tile's loader, with the names the shared screens use. The package's
// compiler flags read `import TileCore` as this module.
import CorePictures
import CorePicturesWeb
import SwiftMultiplatform
import SwiftMultiplatformWebBrowser

public struct ImageSize: Sendable {
    public enum Dimension: Sendable {
        case pixels(Int)
    }
    public var width: Dimension
    public var height: Dimension

    public init(width: Dimension, height: Dimension) {
        self.width = width
        self.height = height
    }

    public static func fixed(_ width: Int, _ height: Int) -> ImageSize {
        ImageSize(width: .pixels(width), height: .pixels(height))
    }

    var longerSide: Int {
        guard case .pixels(let across) = width, case .pixels(let down) = height else { return 0 }
        return max(across, down)
    }
}

public struct ImageRequest: Sendable {
    public var urlString: String
    public var size: ImageSize?

    public init(urlString: String) { self.urlString = urlString }

    public func resized(_ size: ImageSize) -> ImageRequest {
        var request = self
        request.size = size
        return request
    }
}

public struct LoadedImage {
    let bitmap: ImageBitmap

    public func toSwiftMultiplatformBitmap() -> ImageBitmap? { bitmap }
}

public enum ImageResult {
    public struct Success {
        public let image: LoadedImage
    }
    case loaded(Success)
    case failed

    public var success: Success? {
        if case .loaded(let success) = self { success } else { nil }
    }
}

/// Decodes a picture to pixels. One that needs a header is fetched through the cache first.
public struct ImageLoader {
    @MainActor
    public func execute(_ request: ImageRequest) async -> ImageResult {
        let source = PictureSigning.source(request.urlString)
        let side = request.size?.longerSide ?? 0
        var bitmap: ImageBitmap?
        if source.headers.isEmpty {
            bitmap = await ImageBitmap.decode(
                contentsOf: source.url,
                maxPixelSize: side > 0 ? side : nil,
            )
        } else if let fetched = try? await pictureCache.take(source) {
            bitmap = await ImageBitmap.decode(
                contentsOf: fetched.address,
                maxPixelSize: side > 0 ? side : nil,
            )
            pictureCache.giveBack(source)
        }
        return bitmap.map { .loaded(ImageResult.Success(image: LoadedImage(bitmap: $0))) }
            ?? .failed
    }
}

public enum SingletonImageLoader {
    public static func get() -> ImageLoader { ImageLoader() }
}
