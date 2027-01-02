import Foundation

// The list of replaced files is written into the package's `Package.swift`, between two marked
// lines. A manifest that looks for the files itself is not enough: SwiftPM and Xcode keep a
// manifest's result for as long as its text and the environment stay the same, so a new file would
// go unnoticed. Text that changes cannot.

public let blockStart =
    """
    // screen-fallback:begin  Written by `screen-fallback refresh`: the files a more specific \
    file replaces, by platform.
    """
public let blockEnd = "// screen-fallback:end"

/// The marked lines with `replaced` between them, as Swift.
public func manifestBlock(_ replaced: [String: [String]]) -> String {
    var lines = [blockStart]
    if replaced.isEmpty {
        lines.append("let replacedFiles: [String: [String]] = [:]")
    } else {
        lines.append("let replacedFiles: [String: [String]] = [")
        for platform in replaced.keys.sorted() {
            lines.append("    \"\(platform)\": [")
            lines += replaced[platform, default: []].map { "        \"\($0)\"," }
            lines.append("    ],")
        }
        lines.append("]")
    }
    return (lines + [blockEnd]).joined(separator: "\n")
}

/// Where the block is in a manifest's text; nil when it has none.
func blockRange(in manifest: String) -> Range<String.Index>? {
    guard let start = manifest.range(of: "// screen-fallback:begin"),
        let end = manifest.range(of: blockEnd, range: start.upperBound..<manifest.endIndex)
    else { return nil }
    return start.lowerBound..<end.upperBound
}

/// The manifest's text with its block saying `replaced`; nil when it says so already.
public func refreshed(manifest: String, replaced: [String: [String]], file: String) throws
    -> String?
{
    guard let range = blockRange(in: manifest) else {
        throw FallbackProblem(
            file,
            """
            no `// screen-fallback:begin` … `\(blockEnd)` lines to write the replaced files \
            between
            """,
        )
    }
    let block = manifestBlock(replaced)
    return manifest[range] == block ? nil : manifest.replacingCharacters(in: range, with: block)
}

/// What a package's sources say is replaced: every root's files, as paths from the package's
/// folder.
public func replacedFiles(package: String, settings: Settings) -> [String: [String]] {
    replacedFiles(
        in: settings.roots.flatMap { root in
            swiftFiles(under: package + "/" + root).map { root + "/" + $0 }
        },
        settings: settings,
    )
}

/// Throws when the manifest's block is not what the sources say.
public func checkManifest(package: String, settings: Settings) throws {
    let file = package + "/Package.swift"
    let manifest = try String(contentsOfFile: file, encoding: .utf8)
    if try refreshed(
        manifest: manifest,
        replaced: replacedFiles(package: package, settings: settings),
        file: file,
    ) != nil {
        throw FallbackProblem(
            file,
            """
            a file that replaces another was added or removed, and Package.swift does not know: \
            run `screen-fallback refresh`
            """,
        )
    }
}
