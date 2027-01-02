import CoreUILogic
import SwiftMultiplatform

#if !os(Android) && !os(Linux) && !os(WASI)
import CoreGraphics
import Foundation
#endif

/// A made-up poster as a picture to draw.
func posterBitmap(_ picture: PixelImage) -> ImageBitmap? {
    #if os(Android) || os(Linux) || os(WASI)
    return ImageBitmap(pixels: picture.pixels, width: picture.width, height: picture.height)
    #else
    let data = picture.pixels.withUnsafeBufferPointer { Data(buffer: $0) }
    // 0xAARRGGBB in a little-endian word, every pixel opaque.
    let info = CGBitmapInfo(
        rawValue: CGImageAlphaInfo.first.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    )
    guard let provider = CGDataProvider(data: data as CFData),
        let image = CGImage(
            width: picture.width,
            height: picture.height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: picture.width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: info,
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent,
        )
    else { return nil }
    return ImageBitmap(cgImage: image)
    #endif
}
