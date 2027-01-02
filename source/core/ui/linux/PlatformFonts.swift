import CoreUILogic
import Glibc
import SwiftMultiplatform
import SwiftMultiplatformFoundation

/// The family from its file in `fonts/`, which lies beside `assets/`: in the package's folder, and
/// in a packaged app.
func platformFontFamily(_ name: String, _ weights: [FontWeight]) -> FontFamily {
    // realpath gives the whole path, which the library asks for, and nothing when the file is not
    // there.
    guard let file = BundledFonts.files[name],
        let found = realpath("\(ComposeLinux.assets)/../\(BundledFonts.folder)/\(file)", nil)
    else { return GoogleFonts.downloaded(name, weights) }
    defer { free(found) }
    let url = URL(fileURLWithPath: String(cString: found))
    return FontFamily(weights.map { Font(file: url, weight: $0) })
}
