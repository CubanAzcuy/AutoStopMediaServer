import CoreOutsidePlayerApi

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
