import Foundation
import PackagePlugin

/// Every Swift file under a folder, compiled or not, sorted.
private func swiftFiles(under folder: URL) -> [URL] {
    guard
        let walker = FileManager.default.enumerator(
            at: folder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles],
        )
    else { return [] }
    var found: [URL] = []
    for case let file as URL in walker where file.pathExtension == "swift" { found.append(file) }
    return found.sorted { $0.path < $1.path }
}

/// The names of the screens that have a version for a form among `compiled`:
/// `<form>/Name<Form>.swift`, or the same in a platform's folder under the form's. The tool writes
/// a file for each, and the build has to be told their names beforehand.
private func screensWithForms(among compiled: [URL], settings: URL) throws -> [String] {
    struct Group: Decodable { var forms: [String] }
    struct Settings: Decodable {
        var platforms: [String]
        var groups: [Group]
    }
    let read = try JSONDecoder().decode(Settings.self, from: Data(contentsOf: settings))
    var names: Set<String> = []
    for file in compiled {
        var folder = file.deletingLastPathComponent()
        if read.platforms.contains(folder.lastPathComponent) {
            folder = folder.deletingLastPathComponent()
        }
        let form = folder.lastPathComponent
        let ending = form.prefix(1).uppercased() + form.dropFirst() + ".swift"
        let name = file.lastPathComponent
        if read.groups.contains(where: { $0.forms.contains(form) }), name.hasSuffix(ending),
            name.count > ending.count
        {
            names.insert(String(name.dropLast(ending.count)))
        }
    }
    return names.sorted()
}

/// For one module: checks that the package's list of replaced files is current, and writes the
/// module's form choosers. The command runs again whenever a Swift file of the module is added,
/// removed or changed, so a new version of a screen is never passed over.
@main
struct ScreenFallbackPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) async throws -> [Command] {
        guard let module = target as? SourceModuleTarget else { return [] }
        let package = context.package.directoryURL
        let folder = URL(fileURLWithPath: target.directory.string)
        let output = context.pluginWorkDirectoryURL
        let compiled = module.sourceFiles(withSuffix: ".swift").map(\.url)
        let onDisk = swiftFiles(under: folder)
        let fixed = [
            package.appending(path: "Package.swift"),
            package.appending(path: "screen-fallback.json"),
        ]
        let screens = try screensWithForms(among: compiled, settings: fixed[1])
        return [
            .buildCommand(
                displayName: "Screen fallback for \(target.name)",
                executable: try context.tool(named: "screen-fallback").url,
                arguments: [
                    "choosers", "--package", package.path, "--module", target.name, "--folder",
                    folder.path, "--output", output.path,
                ] + compiled.map(\.path),
                inputFiles: fixed + onDisk,
                outputFiles: [output.appending(path: "ScreenFallback.generated.swift")]
                    + screens.map { output.appending(path: $0 + "General.generated.swift") },
            )
        ]
    }
}
