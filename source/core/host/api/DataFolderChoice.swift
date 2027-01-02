/// The folder the terminal app keeps its data in: the one asked for (`--data FOLDER`), or the usual
/// place for `appName`. It is never the folder of `desktopAppName`, nor one inside it.
public struct DataFolderChoice: Equatable, Sendable {
    public enum Refused: Error, Equatable, CustomStringConvertible {
        /// The folder is the desktop app's own.
        case desktopAppFolder(String)
        case notMade(String, reason: String)

        public var description: String {
            switch self {
                case .desktopAppFolder(let folder):
                    """
                    \(folder) is the desktop app's folder. The terminal keeps its own data: \
                    choose another folder.
                    """
                case .notMade(let folder, let reason):
                    "Couldn't make the folder \(folder): \(reason)"
            }
        }
    }

    public var path: String

    /// Chooses the folder and makes it.
    public init(asked: String?, appName: String, desktopAppName: String, folders: any DataFolders)
        throws
    {
        let chosen = folders.resolved(asked ?? folders.folder(appName: appName))
        let desktop = folders.resolved(folders.folder(appName: desktopAppName))
        if chosen == desktop || chosen.hasPrefix(desktop + "/") || chosen.hasPrefix(desktop + "\\")
        {
            throw Refused.desktopAppFolder(chosen)
        }
        do { try folders.makePrivateFolder(chosen) } catch {
            throw Refused.notMade(chosen, reason: "\(error)")
        }
        path = chosen
    }
}
