/// The things a viewer can pick before playing. The screen localizes the names.
public enum PlaybackSetting: Hashable, Sendable, CaseIterable { case version, audio, subtitles }

/// One setting's options. `selectedId`: the picked option's id (nil = the option whose id is nil,
/// e.g. subtitles "Off").
public struct PlaybackChoice: Hashable, Sendable {
    public var options: [PlaybackOption]
    public var selectedId: String?

    public init(options: [PlaybackOption], selectedId: String?) {
        self.options = options
        self.selectedId = selectedId
    }

    public var selected: PlaybackOption? { options.first { $0.id == selectedId } }

    /// Worth opening a list for: there's something else to pick.
    public var changeable: Bool { options.count > 1 }
}

/// One option, as text the presenter made: `label` "English", `detail` "Dolby TrueHD · 7.1 ·
/// Atmos", and `short`, the one-chip form: "English (Dolby TrueHD 7.1 Atmos)". `id`: what the
/// presenter gets back when it's picked (a version or track id; nil for "Off").
public struct PlaybackOption: Hashable, Sendable {
    public var id: String?
    public var label: String
    public var detail: String?
    public var short: String

    public init(id: String?, label: String, detail: String? = nil, short: String? = nil) {
        self.id = id
        self.label = label
        self.detail = detail
        self.short = short ?? label
    }
}

/// What will play: for each setting, its options and which one is picked. A setting with nothing to
/// pick from (no audio tracks) is nil. The presenter makes it (`playbackChoicesOf`); the screen
/// draws it.
public struct PlaybackChoices: Hashable, Sendable {
    public var version: PlaybackChoice?
    public var audio: PlaybackChoice?
    public var subtitles: PlaybackChoice?

    public init(
        version: PlaybackChoice? = nil,
        audio: PlaybackChoice? = nil,
        subtitles: PlaybackChoice? = nil,
    ) {
        self.version = version
        self.audio = audio
        self.subtitles = subtitles
    }

    public subscript(setting: PlaybackSetting) -> PlaybackChoice? {
        switch setting {
            case .version: version
            case .audio: audio
            case .subtitles: subtitles
        }
    }

    /// The settings there are, in the order they're shown.
    public var settings: [PlaybackSetting] { PlaybackSetting.allCases.filter { self[$0] != nil } }

    /// Whether anything is picked (a show has no files, so nothing).
    public var hasPick: Bool { settings.contains { self[$0]?.selected != nil } }
}
