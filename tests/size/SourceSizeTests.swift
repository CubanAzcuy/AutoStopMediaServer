import Foundation
import XCTest

/// Keeps the app's source in small pieces: a file of at most `fileLimit` lines, a function of at
/// most `functionLimit`.
///
/// What was larger when the rule came is listed in `allowances.txt` beside this file, each with the
/// size it may not pass. Make one smaller and lower (or remove) its line; never raise one to get a
/// change in: split the file or the function.
final class SourceSizeTests: XCTestCase {
    static let fileLimit = 300
    static let functionLimit = 60

    func testFilesAndFunctionsStaySmall() throws {
        let here = URL(fileURLWithPath: #filePath)
        let root = here.deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let allowances = try readAllowances(
            here.deletingLastPathComponent().appendingPathComponent("allowances.txt")
        )
        var tooLarge: [String] = []
        for path in swiftFiles(under: root.appendingPathComponent("source")) {
            let name = String(path.path.dropFirst(root.path.count + 1))
            let lines = try String(contentsOf: path, encoding: .utf8).components(separatedBy: "\n")
            // A file ends with a line break: the piece after it is no line.
            let count = lines.last == "" ? lines.count - 1 : lines.count
            let fileAllowed = allowances[name] ?? Self.fileLimit
            if count > fileAllowed {
                tooLarge.append("\(name): \(count) lines, at most \(fileAllowed)")
            }
            for (function, length) in longestFunctions(in: lines) {
                let allowed = allowances["\(name)#\(function)"] ?? Self.functionLimit
                if length > allowed {
                    tooLarge.append(
                        "\(name): func \(function) is \(length) lines, at most \(allowed)"
                    )
                }
            }
        }
        XCTAssertTrue(
            tooLarge.isEmpty,
            "Too large; split them:\n" + tooLarge.sorted().joined(separator: "\n"),
        )
    }

    private func swiftFiles(under folder: URL) -> [URL] {
        let all =
            FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL } ?? []
        return all.filter { $0.pathExtension == "swift" }
    }

    /// Lines of `limit<space>name`; `#` starts a comment line.
    private func readAllowances(_ file: URL) throws -> [String: Int] {
        var allowances: [String: Int] = [:]
        for line in try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n") {
            let parts = line.split(separator: " ", maxSplits: 1)
            guard parts.count == 2, let limit = Int(parts[0]) else { continue }
            allowances[String(parts[1])] = limit
        }
        return allowances
    }

    /// Each function's name with its length in lines, from the line with `func` to the one that
    /// closes its body; of functions with one name, the longest. Braces are counted as they stand,
    /// also in text.
    private func longestFunctions(in lines: [String]) -> [String: Int] {
        var longest: [String: Int] = [:]
        for start in lines.indices {
            guard let name = functionName(in: lines[start]),
                let end = bodyEnd(in: lines, from: start)
            else { continue }
            longest[name] = max(longest[name] ?? 0, end - start + 1)
        }
        return longest
    }

    /// The name after `func`, on a line that isn't a comment.
    private func functionName(in line: String) -> String? {
        let text = line.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("//") { return nil }
        guard let found = (" " + text).range(of: " func ") else { return nil }
        let name = (" " + text)[found.upperBound...]
            .prefix { $0.isLetter || $0.isNumber || $0 == "_" }
        return name.isEmpty ? nil : String(name)
    }

    /// The line on which the body that opens at or after `start` closes; nil for a function without
    /// one (a protocol's).
    private func bodyEnd(in lines: [String], from start: Int) -> Int? {
        var depth = 0
        var opened = false
        for index in start..<lines.count {
            if !opened && index > start
                && (index - start > 12 || functionName(in: lines[index]) != nil)
            {
                return nil
            }
            for character in lines[index] {
                if character == "{" {
                    depth += 1
                    opened = true
                } else if character == "}" {
                    depth -= 1
                }
            }
            if opened && depth <= 0 { return index }
        }
        return nil
    }
}
