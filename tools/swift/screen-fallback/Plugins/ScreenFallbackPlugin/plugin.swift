import Foundation
import PackagePlugin

/// Every Swift file under a folder, compiled or not, sorted.
private func swiftFiles(under folder: URL) -> [URL] {
    guard let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return [] }
    var found: [URL] = []
    for case let file as URL in walker where file.pathExtension == "swift" { found.append(file) }
    return found.sorted { $0.path < $1.path }
}

/// For one module: checks that the package's list of replaced files is current, and writes the module's form choosers. The command runs
/// again whenever a Swift file of the module is added, removed or changed, so a new version of a screen is never passed over.
@main
struct ScreenFallbackPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) async throws -> [Command] {
        guard let module = target as? SourceModuleTarget else { return [] }
        let package = context.package.directoryURL
        let folder = URL(fileURLWithPath: target.directory.string)
        let output = context.pluginWorkDirectoryURL.appending(path: "ScreenFallback.generated.swift")
        let compiled = module.sourceFiles(withSuffix: ".swift").map(\.url)
        let onDisk = swiftFiles(under: folder)
        let fixed = [package.appending(path: "Package.swift"), package.appending(path: "screen-fallback.json")]
        return [.buildCommand(
            displayName: "Screen fallback for \(target.name)",
            executable: try context.tool(named: "screen-fallback").url,
            arguments: ["choosers", "--package", package.path, "--module", target.name, "--folder", folder.path, "--output", output.path] + compiled.map(\.path),
            inputFiles: fixed + onDisk,
            outputFiles: [output])]
    }
}
