/// The browser a web page runs in. Plex picks what to convert to by the player's name, and says nothing of what the player can play, so the page
/// says that itself.
public struct PlexBrowser: Sendable {
    /// Plex's name for it ("Chrome").
    public var name: String
    /// Whether it plays a file of this container and these codecs (Plex's names) as it is. `audio` nil: no sound.
    public var playsFile: @Sendable (_ container: String, _ video: String, _ audio: String?) -> Bool

    public init(name: String, playsFile: @escaping @Sendable (_ container: String, _ video: String, _ audio: String?) -> Bool) {
        self.name = name
        self.playsFile = playsFile
    }

    /// Whether `media`'s file can play here with the picked sound. A browser only plays a file's first sound track and draws no subtitles of
    /// the file, and a Dolby Vision picture without a plain one under it comes out in the wrong colours.
    func plays(_ media: PlexMedia, audioId: String?, subtitleId: String?) -> Bool {
        let streams = media.part.first?.stream ?? []
        guard let container = media.container, let video = streams.first(where: { $0.streamType == 1 }), let codec = video.codec else { return false }
        if video.doviPresent && (video.doviBlCompatId ?? 0) == 0 { return false }
        let sound = streams.filter { $0.streamType == 2 }
        if let audioId, let first = sound.first, String(first.id) != audioId { return false }
        if let subtitleId, streams.contains(where: { String($0.id) == subtitleId && $0.key == nil }) { return false }
        return playsFile(container, codec, sound.first.map { $0.codec ?? "" })
    }
}
