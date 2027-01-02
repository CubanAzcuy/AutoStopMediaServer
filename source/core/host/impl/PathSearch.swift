import Foundation

/// The first of `names` that is a program in one of `folders`.
func firstProgram(_ names: [String], in folders: [String], separator: String) -> String? {
    for folder in folders where !folder.isEmpty {
        for name in names {
            let path = folder.hasSuffix(separator) ? folder + name : folder + separator + name
            var isFolder: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isFolder),
                !isFolder.boolValue, FileManager.default.isExecutableFile(atPath: path)
            {
                return path
            }
        }
    }
    return nil
}

/// A web address and nothing else: what may be handed to another program.
func isWebAddress(_ url: String) -> Bool {
    guard let parts = URLComponents(string: url), let scheme = parts.scheme?.lowercased(),
        parts.host?.isEmpty == false
    else { return false }
    return (scheme == "http" || scheme == "https")
        && !url.contains(where: { $0.isWhitespace || $0 == "\"" })
}

/// Starts `program` with `arguments` and does not wait for it; nothing it prints reaches the
/// terminal. False when it could not start.
func startDetached(_ program: String, _ arguments: [String]) -> Bool {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: program)
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return false }
    return true
}
