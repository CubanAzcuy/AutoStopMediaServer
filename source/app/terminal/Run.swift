import CoreOutsidePlayerApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The command `hourglass`: chooses the data folder, makes the app and draws it.
public func runHourGlass() -> Never {
    let options = ToolOptions("hourglass", version: "0.1", summary: "Hour Glass in a terminal: sign in to a Jellyfin or Plex server and browse it.")
        .option("data", placeholder: "FOLDER", help: "Where the terminal keeps its servers and accounts. It has a folder of its own by default, and never uses the desktop app's.")
        .option("video", placeholder: "window|terminal", help: "Where Play shows the video: in mpv's window (the default), or drawn in this terminal in coloured blocks. ^T plays the other way.")
    runTerminal(options, fullscreen: true) { options in
        let terminal = LocalTerminal.current
        let made = remember { makeParts(dataFolder: options["data"], video: options["video"]) }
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
private func makeParts(dataFolder: String?, video: String?) -> Result<HourGlassParts, any Error> {
    let host = HostComponent()
    guard let picture = pictureNamed(video) else { return .failure(UnknownVideoChoice(given: video ?? "")) }
    do { try TerminalData.use(dataFolder, folders: host.dataFolders) } catch { return .failure(error) }
    let parts = AppComponent().parts(host: host)
    parts.playing.picture = picture
    return .success(parts)
}

/// `--video`'s word as where the picture goes; nil for a word it does not have.
func pictureNamed(_ word: String?) -> PlayerPicture? {
    switch word {
    case nil, "window": .ownWindow
    case "terminal": .thisTerminal
    default: nil
    }
}

struct UnknownVideoChoice: Error, CustomStringConvertible {
    var given: String
    var description: String { "--video is window or terminal, not “\(given)”." }
}
