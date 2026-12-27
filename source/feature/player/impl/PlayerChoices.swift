import SdkApi

// Kotlin's `ui/playback/PlaybackChoices.kt`, the data half: what the player's own settings panel needs.

/// The things a viewer can pick. The screen localizes the names.
public enum PlaybackSetting: CaseIterable, Hashable, Sendable {
    case version, audio, subtitles

    var title: String {
        switch self {
        case .version: "Version"
        case .audio: "Audio"
        case .subtitles: "Subtitles"
        }
    }
}

/// What will play: for each setting, its options and which one is picked. A setting with nothing to pick from (no audio tracks) is left out.
/// Read it in `PlaybackSetting.allCases`' order.
public typealias PlaybackChoices = [PlaybackSetting: PlaybackChoice]

/// One setting's options. `selectedId`: the picked option's id (nil = the option whose id is nil, e.g. subtitles "Off").
public struct PlaybackChoice: Hashable, Sendable {
    public var options: [PlaybackOption]
    public var selectedId: String?

    public var selected: PlaybackOption? { options.first { $0.id == selectedId } }

    /// Worth opening a list for: there's something else to pick.
    public var changeable: Bool { options.count > 1 }
}

/// One option, as text: `label` "English", `detail` "Default", and `short`, the one-line form: "English (Dolby TrueHD 7.1 Atmos)".
/// `id`: what the presenter gets back when it's picked (a version or track id; nil for "Off").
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
