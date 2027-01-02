import CoreUILogic
import Foundation
import XCTest

#if canImport(CoreText)
import CoreText
#endif

final class BundledFontsTests: XCTestCase {
    private static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent(BundledFonts.folder)

    func testEveryFamilyOfTheTypographyHasAFile() {
        XCTAssertEqual(
            BundledFonts.files.keys.sorted(),
            ["Anton", "Bebas Neue", "Figtree", "Space Grotesk", "Unbounded"],
        )
    }

    func testEveryFileIsThereWithItsLicence() {
        for file in BundledFonts.files.values {
            XCTAssertTrue(
                FileManager.default.fileExists(
                    atPath: Self.folder.appendingPathComponent(file).path
                ),
                file,
            )
            let licence = "OFL-" + file.replacingOccurrences(of: ".ttf", with: ".txt")
            XCTAssertTrue(
                FileManager.default.fileExists(
                    atPath: Self.folder.appendingPathComponent(licence).path
                ),
                licence,
            )
        }
    }

    #if canImport(CoreText)
    func testEveryFileHoldsItsFamily() {
        for (family, file) in BundledFonts.files {
            let descriptors =
                CTFontManagerCreateFontDescriptorsFromURL(
                    Self.folder.appendingPathComponent(file) as CFURL
                ) as? [CTFontDescriptor]
            let families = Set(
                (descriptors ?? [])
                    .compactMap {
                        CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String
                    }
            )
            XCTAssertEqual(families, [family], file)
        }
    }
    #endif
}
