import CoreUILogic

/// Made-up choices for the "What will play" demo, as the Kotlin app's `SamplePlaybackChoices`.
public let samplePlaybackChoices = PlaybackChoices(
    version: PlaybackChoice(
        options: [
            PlaybackOption(
                id: "uhd",
                label: "4K Dolby Vision P7",
                detail: "MKV · 62 Mbps",
                short: "4K Dolby Vision P7 (HEVC)",
            ),
            PlaybackOption(
                id: "hd",
                label: "1080p",
                detail: "MKV · 18 Mbps",
                short: "1080p (H.264)",
            ),
        ],
        selectedId: "uhd",
    ),
    audio: PlaybackChoice(
        options: [
            PlaybackOption(
                id: "1",
                label: "English",
                detail: "Default",
                short: "English (TrueHD 7.1 Atmos)",
            ),
            PlaybackOption(
                id: "2",
                label: "English",
                detail: "Commentary",
                short: "English (DD 5.1)",
            ),
            PlaybackOption(id: "3", label: "French", short: "French (DD+ 5.1)"),
        ],
        selectedId: "1",
    ),
    subtitles: PlaybackChoice(
        options: [
            PlaybackOption(id: nil, label: "Off"),
            PlaybackOption(id: "10", label: "English", detail: "SDH", short: "English (SRT)"),
            PlaybackOption(id: "11", label: "English", short: "English Forced (PGS)"),
            PlaybackOption(id: "12", label: "Spanish", short: "Spanish (SRT)"),
        ],
        selectedId: nil,
    ),
)

extension PlaybackChoices {
    /// The choices with `id` picked for `setting`.
    public func picking(_ setting: PlaybackSetting, id: String?) -> PlaybackChoices {
        var next = self
        switch setting {
            case .version: next.version?.selectedId = id
            case .audio: next.audio?.selectedId = id
            case .subtitles: next.subtitles?.selectedId = id
        }
        return next
    }
}
