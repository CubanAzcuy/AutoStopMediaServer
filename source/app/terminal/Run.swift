import CoreOutsidePlayerApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The command `hourglass`: chooses the data folder, makes the app and draws it.
public func runHourGlass() -> Never {
    let options = ToolOptions(
        "hourglass",
        version: "0.1",
        summary: "Hour Glass in a terminal: sign in to a Jellyfin or Plex server and browse it.",
    )
    .option(
        "data",
        placeholder: "FOLDER",
        help:
            """
            Where the terminal keeps its servers and accounts. It has a folder of its own by \
            default, and never uses the desktop app's.
            """,
    )
    .option(
        "video",
        placeholder: "window|terminal",
        help:
            """
            Where Play shows the video: in mpv's window (the default), or drawn in this terminal \
            in coloured blocks. ^T plays the other way.
            """,
    )
    runTerminal(options, fullscreen: true) { options in
        let terminal = LocalTerminal.current
        let made = remember { makeWiring(dataFolder: options["data"], video: options["video"]) }
        switch made {
            case .success(let wiring):
                // The command ends only when the player is closed and the server knows where it
                // stopped.
                LaunchedEffect(0) { _ in terminal.beforeExit { await wiring.playing.finished() } }
                if terminal.isInteractive {
                    HourGlassTerminal(wiring)
                } else {
                    LaunchedEffect(0) { _ in
                        terminal.fail("hourglass needs a terminal: it has no output to pipe yet.")
                    }
                }
            case .failure(let refused):
                LaunchedEffect(0) { _ in terminal.fail("\(refused)") }
        }
    }
}

/// The folder first: the app's database opens where `TerminalData` says, and nowhere else.
private func makeWiring(dataFolder: String?, video: String?) -> Result<TerminalWiring, any Error> {
    let host = HostComponent()
    guard let picture = pictureNamed(video) else {
        return .failure(UnknownVideoChoice(given: video ?? ""))
    }
    do { try TerminalData.use(dataFolder, folders: host.dataFolders) } catch {
        return .failure(error)
    }
    let wiring = AppComponent().terminalWiring(host: host)
    wiring.playing.picture = picture
    return .success(wiring)
}
