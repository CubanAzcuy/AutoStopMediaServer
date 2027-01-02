import CoreHostApi
import Foundation
import SafeDI

// This computer, as Windows has it. The same types are in the folders of the other systems; the
// build takes one folder.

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
        (environment["LOCALAPPDATA"] ?? home + "\\AppData\\Local") + "\\" + appName
    }

    /// A folder under the user's profile is the user's own already.
    public func makePrivateFolder(_ path: String) throws {
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
    }

    public func resolved(_ path: String) -> String {
        URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
    }
}

@Instantiable(fulfillingAdditionalTypes: [ProgramFinder.self])
public struct SystemProgramFinder: ProgramFinder, Instantiable {
    public init() {}

    /// The variable is spelled `Path` there, and a program's file has an ending.
    public func path(of program: String) -> String? {
        let environment = ProcessInfo.processInfo.environment
        let folders = (environment["Path"] ?? environment["PATH"] ?? "").split(separator: ";")
            .map(String.init)
        let endings = (environment["PATHEXT"] ?? ".EXE;.CMD;.BAT").split(separator: ";")
            .map { String($0).lowercased() }
        let names = program.contains(".") ? [program] : endings.map { program + $0 }
        return firstProgram(names, in: folders, separator: "\\")
    }
}

@Instantiable(fulfillingAdditionalTypes: [LinkOpener.self])
public struct SystemLinkOpener: LinkOpener, Instantiable {
    public init() {}

    /// Windows' own opener, handed the address as one argument: no command line reads it.
    public func open(_ url: String) -> Bool {
        guard isWebAddress(url), let opener = SystemProgramFinder().path(of: "rundll32") else {
            return false
        }
        return startDetached(opener, ["url.dll,FileProtocolHandler", url])
    }
}

@Instantiable(fulfillingAdditionalTypes: [HostDevice.self])
public struct SystemHostDevice: HostDevice, Instantiable {
    public init() {}

    public var systemName: String { "Windows" }
    public var deviceName: String { "Terminal on Windows" }
}

@Instantiable(fulfillingAdditionalTypes: [InstallHints.self])
public struct SystemInstallHints: InstallHints, Instantiable {
    public init() {}

    public func hint(for program: String) -> String {
        "Install it with: scoop install \(program) (or choco install \(program))"
    }
}
