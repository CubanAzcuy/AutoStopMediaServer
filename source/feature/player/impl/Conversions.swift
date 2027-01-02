import SdkApi

/// The stream the server may be converting or repackaging for this player, so that it is told to
/// stop once that stream is left (see `LibraryApi.endConversion`): each one once.
final class Conversions {
    private var open: PlaybackStream?

    /// `stream` is playing now. A file played as it is costs the server no conversion.
    func opened(_ stream: PlaybackStream) { open = stream.method == .directPlay ? nil : stream }

    /// The play session to end before `next` is opened (nil: nothing is opened after it); nil:
    /// none.
    func leaving(for next: PlaybackStream?) -> String? {
        guard let left = open, left != next else { return nil }
        open = nil
        return left.playSessionId
    }
}
