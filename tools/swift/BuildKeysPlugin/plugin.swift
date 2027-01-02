import Foundation
import PackagePlugin

/// Puts the keys of the outside services into the build: `trakt.clientId=`, `trakt.clientSecret=`,
/// `apify.token=`, `reports.email=` and `reports.gmailAppPassword=` in the repo's local.properties
/// (as the Kotlin app reads them), else the TRAKT_CLIENT_ID, TRAKT_CLIENT_SECRET, APIFY_TOKEN,
/// REPORTS_EMAIL and REPORTS_GMAIL_APP_PASSWORD environment variables, else empty. The Swift file
/// is written into the build folder (.build, never in the repo). No key is ever printed.
/// HG_NO_GEMINI_KEY=1 builds without them, as it does without the Gemini key.
@main
struct BuildKeysPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) async throws -> [Command] {
        let output = context.pluginWorkDirectoryURL.appendingPathComponent("generated")
        let script = context.package.directoryURL.appendingPathComponent(
            "tools/swift/BuildKeysPlugin/write-keys.sh"
        )
        let environment = ProcessInfo.processInfo.environment
        return [
            .prebuildCommand(
                displayName: "Writing the service keys into the build",
                executable: URL(fileURLWithPath: "/bin/sh"),
                arguments: [
                    script.path, context.package.directoryURL.path, output.path,
                    context.pluginWorkDirectoryURL.path,
                ],
                environment: [
                    "TRAKT_CLIENT_ID": environment["TRAKT_CLIENT_ID"] ?? "",
                    "TRAKT_CLIENT_SECRET": environment["TRAKT_CLIENT_SECRET"] ?? "",
                    "APIFY_TOKEN": environment["APIFY_TOKEN"] ?? "",
                    "REPORTS_EMAIL": environment["REPORTS_EMAIL"] ?? "",
                    "REPORTS_GMAIL_APP_PASSWORD": environment["REPORTS_GMAIL_APP_PASSWORD"] ?? "",
                    "HG_NO_GEMINI_KEY": environment["HG_NO_GEMINI_KEY"] ?? "",
                    "PATH": "/usr/bin:/bin",
                ],
                outputFilesDirectory: output,
            )
        ]
    }
}
