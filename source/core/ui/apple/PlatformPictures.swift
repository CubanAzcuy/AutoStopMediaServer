import CoreGraphics
import Foundation
import SwiftMultiplatform

func makeImageBitmap(_ picture: PixelImage) -> ImageBitmap? {
    let data = picture.pixels.withUnsafeBufferPointer { Data(buffer: $0) }
    // 0xAARRGGBB in a little-endian word, the colours not multiplied by the transparency.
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
}
