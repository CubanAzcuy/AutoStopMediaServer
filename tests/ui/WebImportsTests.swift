import Foundation
import Testing

/// The web build links FoundationEssentials only. One `import Foundation` in a file it compiles
/// brings the whole library and ICU along: some 36 MB of the download. Shared code writes `import
/// CoreBasics`, which gives each platform its own.
struct WebImportsTests {
    /// Folders a web build leaves out, or where a platform has its own.
    private let notForTheWeb = [
        "/apple/", "/linux/", "/android/", "/windows/", "/core/storage/impl/",
        "/core/basics/foundation/",
        // The terminal render and the modules only it has.
        "/terminal/", "/core/terminalui/", "/core/host/", "/core/outsideplayer/",
    ]

    @Test func noFileForTheWebImportsAllOfFoundation() throws {
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../source").standardized
        let files = FileManager.default.enumerator(at: source, includingPropertiesForKeys: nil)
        var seen = 0
        var offenders: [String] = []
        while let file = files?.nextObject() as? URL {
            guard file.pathExtension == "swift", !notForTheWeb.contains(where: file.path.contains)
            else { continue }
            seen += 1
            var depth = 0
            for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
                let code = line.drop(while: \.isWhitespace)
                if code.hasPrefix("#if ") { depth += 1 }
                if code.hasPrefix("#endif") { depth -= 1 }
                // Under a condition it is taken to be for another platform.
                if depth == 0, code.contains(#/^(@\w+ |public )*import Foundation\b/#) {
                    offenders.append(String(file.path.dropFirst(source.path.count + 1)))
                }
            }
        }
        #expect(seen > 100, "the sources were not found: has the folder moved?")
        #expect(
            offenders.isEmpty,
            "write `import CoreBasics` in place of `import Foundation`: \(offenders)",
        )
    }
}
