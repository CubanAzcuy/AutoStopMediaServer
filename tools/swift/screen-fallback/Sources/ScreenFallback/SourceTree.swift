import Foundation

/// The Swift files under a folder, as paths from it with `/` between, sorted. Folders whose name
/// starts with a dot are passed over.
public func swiftFiles(under folder: String) -> [String] {
    let base = URL(fileURLWithPath: folder).standardizedFileURL
    guard
        let walker = FileManager.default.enumerator(
            at: base,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles],
        )
    else { return [] }
    var found: [String] = []
    for case let file as URL in walker where file.pathExtension == "swift" {
        found.append(String(file.standardizedFileURL.path.dropFirst(base.path.count + 1)))
    }
    return found.sorted()
}

/// `a/b/X.swift` as its folder (`a/b`, or "" at the top) and its name (`X.swift`).
func split(_ path: String) -> (folder: String, name: String) {
    guard let slash = path.lastIndex(of: "/") else { return ("", path) }
    return (String(path[..<slash]), String(path[path.index(after: slash)...]))
}

func joined(_ folder: String, _ name: String) -> String {
    folder.isEmpty ? name : folder + "/" + name
}

/// `tv` as it ends a function's name: `Tv`.
func capitalized(_ form: String) -> String { form.prefix(1).uppercased() + form.dropFirst() }
