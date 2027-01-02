import CoreUILogic
import SwiftMultiplatform

/// The family from its file, which the site serves from `fonts/` beside the page. A family with no file there is used if the reader's
/// computer has it: nothing is downloaded from anywhere else.
public func bundledFontFamily(_ name: String, _ weights: [FontWeight]) -> FontFamily {
    guard let file = BundledFonts.files[name] else {
        return FontFamily(weights.map { Font(name, weight: $0) })
    }
    return FontFamily(weights.map { Font(url: "\(BundledFonts.folder)/\(file)", weight: $0) })
}
