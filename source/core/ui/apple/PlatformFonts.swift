import CoreUILogic
import Foundation
import SwiftMultiplatform

/// The family from its file in the app bundle, registered by the library on first use.
func platformFontFamily(_ name: String, _ weights: [FontWeight]) -> FontFamily {
    guard let file = BundledFonts.files[name],
        let url = Bundle.main.url(
            forResource: file,
            withExtension: nil,
            subdirectory: BundledFonts.folder,
        )
    else { return GoogleFonts.downloaded(name, weights) }
    return FontFamily(weights.map { Font(file: url, weight: $0) })
}
