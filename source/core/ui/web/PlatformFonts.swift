import CoreFontsWeb
import SwiftMultiplatform

func platformFontFamily(_ name: String, _ weights: [FontWeight]) -> FontFamily {
    bundledFontFamily(name, weights)
}
