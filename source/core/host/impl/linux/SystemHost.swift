import CoreHostApi
import Foundation
import SafeDI

// This computer, as Linux has it. The same types are in the folders of the other systems; the build
// takes one folder.

@Instantiable(fulfillingAdditionalTypes: [DataFolders.self])
public struct SystemDataFolders: DataFolders, Instantiable {
    private let environment: [String: String]
    private let home: String

    public init() {
        self.init(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory())
    }

    public init(environment: [String: String], home: String) {
        self.environment = environment
        self.home = home
    }

    public func folder(appName: String) -> String {
        (environment["XDG_DATA_HOME"].flatMap { $0.hasPrefix("/") ? $0 : nil } ?? home
            + "/.local/share") + "/" + appName
    }

    public func makePrivateFolder(_ path: String) throws {
        try FileManager.default.createDirectory(
            atPath: path,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700],
        )
    }

    public func resolved(_ path: String) -> String {
        let whole = path == "~" || path.hasPrefix("~/") ? home + path.dropFirst() : path
        return URL(fileURLWithPath: whole).standardizedFileURL.resolvingSymlinksInPath().path
    }
}

@Instantiable(fulfillingAdditionalTypes: [ProgramFinder.self])
public struct SystemProgramFinder: ProgramFinder, Instantiable {
    public init() {}

    public func path(of program: String) -> String? {
        if program.contains("/") { return firstProgram([program], in: ["/"], separator: "") }
        let folders =
            (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/local/bin:/usr/bin:/bin")
            .split(separator: ":").map(String.init)
        return firstProgram([program], in: folders, separator: "/")
    }
}

@Instantiable(fulfillingAdditionalTypes: [LinkOpener.self])
public struct SystemLinkOpener: LinkOpener, Instantiable {
    public init() {}

    public func open(_ url: String) -> Bool {
        guard isWebAddress(url) else { return false }
        return SystemProgramFinder().path(of: "xdg-open").map { startDetached($0, [url]) } ?? false
    }
}

@Instantiable(fulfillingAdditionalTypes: [HostDevice.self])
public struct SystemHostDevice: HostDevice, Instantiable {
    public init() {}

    public var systemName: String { "Linux" }
    public var deviceName: String { "Terminal on Linux" }
}

@Instantiable(fulfillingAdditionalTypes: [InstallHints.self])
public struct SystemInstallHints: InstallHints, Instantiable {
    public init() {}

    public func hint(for program: String) -> String {
        "Install it with your package manager, for example: sudo apt install \(program)"
    }
}
