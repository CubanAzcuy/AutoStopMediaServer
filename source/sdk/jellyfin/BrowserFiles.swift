/// What a browser makes of a file, for a server that isn't told what the browser plays (Plex).
extension JellyfinBrowser {
    /// The name servers know it by ("Chrome").
    public var name: String {
        let kind = BrowserKind(userAgent: userAgent, touchPoints: touchPoints)
        if kind.edge { return "Microsoft Edge" }
        if kind.opera { return "Opera" }
        if kind.firefox { return "Firefox" }
        return kind.safari ? "Safari" : "Chrome"
    }

    /// Whether it plays such a file as it is, by the same answers Jellyfin is given. `audio` nil: the file has no sound.
    public func playsFile(container: String, video: String, audio: String?) -> Bool {
        browserProfile(self).directPlayProfiles.contains { profile in
            profile.type == "Video" && listed(container, in: profile.container) && listed(video, in: profile.videoCodec)
                && (audio.map { listed($0, in: profile.audioCodec) } ?? true)
        }
    }

    private func listed(_ name: String, in names: String) -> Bool {
        names.split(separator: ",").contains(Substring(name.lowercased()))
    }
}
