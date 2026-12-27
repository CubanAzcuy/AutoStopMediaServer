import SwiftMultiplatform

func makeImageBitmap(_ picture: PixelImage) -> ImageBitmap? {
    ImageBitmap(pixels: picture.pixels, width: picture.width, height: picture.height)
}
