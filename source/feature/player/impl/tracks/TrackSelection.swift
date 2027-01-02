import FeaturePlayerApi

/// What to select in a directly played file: the server sends the whole file, every track in it,
/// and the player would play its own default otherwise. The port of Kotlin's `selectTracks`.
struct TrackSelection: Equatable {
    /// The audio track to select; nil: leave it as it is.
    var audio: String?
    var subtitle: SubtitleSelection

    /// `audioPosition` / `subtitlePosition`: the tracks' places in `fileAudio` / `fileSubtitles`,
    /// the file's own audio / subtitle tracks as the server lists them; `sidecarId`: or the
    /// subtitle file loaded next to it. Nil while the player knows no tracks yet. Only what differs
    /// from what is selected is given.
    static func of(
        _ tracks: [VideoEngineTrack],
        fileAudio: [FileTrack],
        fileSubtitles: [FileTrack],
        audioPosition: Int?,
        subtitlePosition: Int?,
        sidecarId: String?,
        subtitlesOff: Bool,
    ) -> TrackSelection? {
        if tracks.isEmpty { return nil }
        let audio = tracks.filter { $0.kind == .audio }
        // Subtitle files loaded next to the video aren't among the file's own tracks. A file's
        // track is labelled with its id.
        let text = tracks.filter { $0.kind == .subtitle }
        let ownText = text.filter { !$0.isExternal && !$0.label.contains(SidecarSubtitle.idPrefix) }
        let wantedAudio = audioPosition.flatMap { matchTracks(fileAudio, audio)[$0] }
        let wantedText: VideoEngineTrack? =
            if let sidecarId {
                text.first { $0.label.hasSuffix(sidecarId) }
            } else {
                subtitlePosition.flatMap { matchTracks(fileSubtitles, ownText)[$0] }
            }
        let selected = text.first { $0.isSelected }
        let subtitle: SubtitleSelection =
            if subtitlesOff || wantedText == nil {
                selected == nil ? .unchanged : .off
            } else {
                wantedText?.id == selected?.id ? .unchanged : .track(wantedText!.id)
            }
        return TrackSelection(
            audio: wantedAudio?.isSelected == false ? wantedAudio?.id : nil,
            subtitle: subtitle,
        )
    }
}

enum SubtitleSelection: Equatable {
    case unchanged, off
    case track(String)
}
