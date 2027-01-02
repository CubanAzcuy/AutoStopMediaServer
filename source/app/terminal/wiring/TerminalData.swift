import CoreHostApi
import CoreStorageImpl

/// Where the terminal keeps its servers, accounts and settings: a folder of its own, never the
/// desktop app's. The command's start chooses it (`--data FOLDER`, or the usual place) before the
/// app is made; the database and the files beside it follow.
public enum TerminalData {
    /// The folder's name in the system's place for an app's data. Not the desktop app's
    /// (`DatabaseFile.appName`).
    public static let appName = DatabaseFile.appName + ".terminal"

    /// The folder in use; nil until `use` chose it.
    public private(set) nonisolated(unsafe) static var folder: DataFolderChoice?

    /// Chooses `asked`, or the usual place, and makes the folder. The desktop app's folder is
    /// refused.
    @discardableResult
    public static func use(_ asked: String?, folders: any DataFolders) throws -> DataFolderChoice {
        let choice = try DataFolderChoice(
            asked: asked,
            appName: appName,
            desktopAppName: DatabaseFile.appName,
            folders: folders,
        )
        folder = choice
        return choice
    }

    /// The database in the chosen folder. There is no other answer: without a chosen folder the app
    /// does not start.
    static var databaseFile: DatabaseFile {
        guard let folder else {
            fatalError(
                "The terminal's data folder is chosen before the app is made (TerminalData.use)"
            )
        }
        return DatabaseFile(path: folder.path + "/" + DatabaseFile.fileName)
    }

    /// The wrong PIN tries, in the same folder.
    static var pinTriesFile: PinTriesFile {
        guard let folder else {
            fatalError(
                "The terminal's data folder is chosen before the app is made (TerminalData.use)"
            )
        }
        return PinTriesFile(folder: folder.path)
    }
}
