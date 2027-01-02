import FeaturePlayerApi

/// What to select in a directly played file: the server sends the whole file, every track in it,
/// and the player would play its own default otherwise. The port of Kotlin's `selectTracks`.
struct TrackSelection: Equatable {
    /// The audio track to select; nil: leave it as it is.
    var audio: String?
    var subtitle: SubtitleSelection

    /// `file`: the file being played, and what is picked of it. Nil while the player knows no
    /// tracks
    /// yet. Only what differs from what is selected is given.
    static func of(_ tracks: [VideoEngineTrack], file: FileSelection) -> TrackSelection? {
        if tracks.isEmpty { return nil }
        let audio = tracks.filter { $0.kind == .audio }
        // Subtitle files loaded next to the video aren't among the file's own tracks. A file's
        // track is labelled with its id.
        let text = tracks.filter { $0.kind == .subtitle }
        let ownText = text.filter { !$0.isExternal && !$0.label.contains(SidecarSubtitle.idPrefix) }
        let wantedAudio = file.audioPosition.flatMap { matchTracks(file.audio, audio)[$0] }
        let wantedText: VideoEngineTrack? =
            if let sidecarId = file.sidecarId {
                text.first { $0.label.hasSuffix(sidecarId) }
            } else {
                file.subtitlePosition.flatMap { matchTracks(file.subtitles, ownText)[$0] }
            }
        let selected = text.first { $0.isSelected }
        let subtitle: SubtitleSelection =
            if !file.subtitlesOff, let wantedText {
                wantedText.id == selected?.id ? .unchanged : .track(wantedText.id)
            } else {
                selected == nil ? .unchanged : .off
            }
        return TrackSelection(
            audio: wantedAudio?.isSelected == false ? wantedAudio?.id : nil,
            subtitle: subtitle,
        )
    }
}

/// A played file's tracks as the server lists them, and what is picked of them.
struct FileSelection {
    /// The file's own audio tracks.
    let audio: [FileTrack]
    /// The file's own subtitle tracks.
    let subtitles: [FileTrack]
    /// The picked tracks' places in `audio` / `subtitles`.
    let audioPosition: Int?
    let subtitlePosition: Int?
    /// Or the picked subtitle file loaded next to it.
    let sidecarId: String?
    let subtitlesOff: Bool
}

extension FileSelection {
    init(_ playing: NowPlaying) {
        self.init(
            audio: playing.fileAudio,
            subtitles: playing.fileSubtitles,
            audioPosition: playing.audioPosition,
            subtitlePosition: playing.subtitlePosition,
            sidecarId: playing.sidecarSubtitle?.id,
            subtitlesOff: playing.subtitlesOff,
        )
    }
}

enum SubtitleSelection: Equatable {
    case unchanged, off
    case track(String)
}
