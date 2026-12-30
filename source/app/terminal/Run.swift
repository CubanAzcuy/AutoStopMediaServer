import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The command `hourglass`: chooses the data folder, makes the app and draws it.
public func runHourGlass() -> Never {
    let options = ToolOptions("hourglass", version: "0.1", summary: "Hour Glass in a terminal: sign in to a Jellyfin or Plex server and browse it.")
        .option("data", placeholder: "FOLDER", help: "Where the terminal keeps its servers and accounts. It has a folder of its own by default, and never uses the desktop app's.")
    runTerminal(options, fullscreen: true) { options in
        let terminal = LocalTerminal.current
        let made = remember { makeParts(dataFolder: options["data"]) }
        switch made {
        case .success(let parts):
            // The command ends only when the player is closed and the server knows where it stopped.
            LaunchedEffect(0) { _ in terminal.beforeExit { await parts.playing.finished() } }
            if terminal.isInteractive {
                HourGlassTerminal(parts)
            } else {
                LaunchedEffect(0) { _ in terminal.fail("hourglass needs a terminal: it has no output to pipe yet.") }
            }
        case .failure(let refused):
            LaunchedEffect(0) { _ in terminal.fail("\(refused)") }
        }
    }
}

/// The folder first: the app's database opens where `TerminalData` says, and nowhere else.
private func makeParts(dataFolder: String?) -> Result<HourGlassParts, any Error> {
    let host = HostComponent()
    do { try TerminalData.use(dataFolder, folders: host.dataFolders) } catch { return .failure(error) }
    return .success(AppComponent().parts(host: host))
}
