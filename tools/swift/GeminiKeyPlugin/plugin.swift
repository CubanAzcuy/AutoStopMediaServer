import Foundation
import PackagePlugin

/// Puts the Gemini API key for spoken search into the build: `gemini.apiKey=` in the repo's
/// local.properties (as the Kotlin app reads it), else the GEMINI_API_KEY environment variable,
/// else empty. The Swift file is written into the build folder (.build, never in the repo). The key
/// is never printed. HG_NO_GEMINI_KEY=1 builds without it.
@main
struct GeminiKeyPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) async throws -> [Command] {
        let output = context.pluginWorkDirectoryURL.appendingPathComponent("generated")
        let script = context.package.directoryURL.appendingPathComponent(
            "tools/swift/GeminiKeyPlugin/write-key.sh"
        )
        let environment = ProcessInfo.processInfo.environment
        return [
            .prebuildCommand(
                displayName: "Writing the Gemini key into the build",
                executable: URL(fileURLWithPath: "/bin/sh"),
                arguments: [
                    script.path, context.package.directoryURL.path, output.path,
                    context.pluginWorkDirectoryURL.path,
                ],
                environment: [
                    "GEMINI_API_KEY": environment["GEMINI_API_KEY"] ?? "",
                    "HG_NO_GEMINI_KEY": environment["HG_NO_GEMINI_KEY"] ?? "",
                    "PATH": "/usr/bin:/bin",
                ],
                outputFilesDirectory: output,
            )
        ]
    }
}
