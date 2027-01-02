/// Where this computer keeps an app's data. The terminal app has a folder of its own and never
/// opens the desktop app's.
public protocol DataFolders: Sendable {
    /// The usual folder for the app named `appName`: Application Support on a Mac, `XDG_DATA_HOME`
    /// (or `~/.local/share`) on Linux, `LOCALAPPDATA` on Windows.
    func folder(appName: String) -> String
    /// Makes `path` and what is above it, for its owner only where the system has such a thing (the
    /// database holds access tokens).
    func makePrivateFolder(_ path: String) throws
    /// `path` as the system names it: no `~`, no `..`, no symbolic links. For comparing two
    /// folders.
    func resolved(_ path: String) -> String
}
