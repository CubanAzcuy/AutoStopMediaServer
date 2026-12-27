import SwiftMultiplatform

func platformFontFamily(_ name: String, _ weights: [FontWeight]) -> FontFamily {
    GoogleFonts.downloaded(name, weights)
}
