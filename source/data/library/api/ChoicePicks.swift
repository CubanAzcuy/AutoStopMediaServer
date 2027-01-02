import SdkApi

/// What to play a title with: the version and its audio and subtitle tracks (nil subtitles: off).
public struct Picks: Equatable, Sendable {
    public var versionId: String?
    public var audioId: String?
    public var subtitleId: String?

    public init(versionId: String?, audioId: String?, subtitleId: String?) {
        self.versionId = versionId
        self.audioId = audioId
        self.subtitleId = subtitleId
    }
}

extension MediaVersion {
    /// The server's default audio (or the first).
    public func defaultAudio() -> AudioTrack? { audio.first { $0.isDefault } ?? audio.first }

    /// The server's default subtitles (or forced ones), else off.
    public func defaultSubtitle() -> SubtitleTrack? {
        subtitles.first { $0.isDefault } ?? subtitles.first { $0.isForced }
    }
}

extension Optional where Wrapped == ItemChoice {
    /// The picks for `versions` from the account's last `ItemChoice` (nil: the server's defaults).
    /// The version by id (else the first); audio by id, else the same language, else the default;
    /// subtitles likewise, and off when they were last turned off.
    public func picksFor(_ versions: [MediaVersion]) -> Picks {
        guard let version = versions.first(where: { $0.id == self?.versionId }) ?? versions.first
        else {
            return Picks(versionId: nil, audioId: nil, subtitleId: nil)
        }
        guard let choice = self else {
            return Picks(
                versionId: version.id,
                audioId: version.defaultAudio()?.id,
                subtitleId: version.defaultSubtitle()?.id,
            )
        }
        let audio =
            version.audio.first { $0.id == choice.audioId }
            ?? choice.audioLanguage.flatMap { language in
                version.audio.first { $0.language == language }
            }
            ?? version.defaultAudio()
        var subtitle: SubtitleTrack?
        if choice.subtitleId != nil || choice.subtitleLanguage != nil {
            subtitle =
                version.subtitles.first { $0.id == choice.subtitleId }
                ?? choice.subtitleLanguage.flatMap { language in
                    version.subtitles.first { $0.language == language }
                }
        }
        return Picks(versionId: version.id, audioId: audio?.id, subtitleId: subtitle?.id)
    }
}

extension ItemChoice {
    public func picksFor(_ versions: [MediaVersion]) -> Picks { Optional(self).picksFor(versions) }
}

/// The choice to remember for these picks: the ids, and the tracks' languages (for another
/// version).
public func choiceOf(
    _ versions: [MediaVersion],
    versionId: String?,
    audioId: String?,
    subtitleId: String?,
) -> ItemChoice {
    let version = versions.first { $0.id == versionId } ?? versions.first
    return ItemChoice(
        versionId: version?.id,
        audioId: audioId,
        audioLanguage: version?.audio.first { $0.id == audioId }?.language,
        subtitleId: subtitleId,
        subtitleLanguage: version?.subtitles.first { $0.id == subtitleId }?.language,
    )
}
