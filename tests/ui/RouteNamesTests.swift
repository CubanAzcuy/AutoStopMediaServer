import Foundation
import Testing

/// Every screen has a short name in the browser's address (`app/web/RouteNames.swift`): a new key
/// without one would show its type's long name there. Read from the sources, as the names exist
/// only in the browser's build.
struct RouteNamesTests {
    /// The keys of the shell's own stack: the address names them by the shell's tab, never by
    /// these.
    private let insideTheShell: Set<String> = ["Home", "Movies", "Shows", "Search"]

    @Test func everyScreenHasAShortName() throws {
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../source").standardized
        let names = try String(
            contentsOf: source.appendingPathComponent("app/web/RouteNames.swift"),
            encoding: .utf8,
        )
        let files = FileManager.default.enumerator(
            at: source.appendingPathComponent("feature"),
            includingPropertiesForKeys: nil,
        )
        var keys: Set<String> = []
        while let file = files?.nextObject() as? URL {
            guard file.pathExtension == "swift" else { continue }
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in text.matches(of: #/struct (\w+): NavKey/#) { keys.insert(String(match.1)) }
        }
        #expect(keys.count > 10, "the keys were not found: has the source moved?")
        // Spaces and line breaks taken out: a long call is written over several lines.
        let calls = names.filter { !$0.isWhitespace }
        let unnamed = keys.subtracting(insideTheShell)
            .filter { !calls.contains("names.add(\($0).self") }.sorted()
        #expect(unnamed.isEmpty, "give these a name in RouteNames.swift: \(unnamed)")
    }
}
