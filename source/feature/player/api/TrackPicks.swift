import CorePresenter
import CoreUILogic
import DataLibraryApi
import SdkApi
import SwiftMultiplatformRuntime

// In Kotlin this is in feature/main/api; here it is with the player, which the title page opens
// with the picks.

/// Which version, audio and subtitles a title plays with, for a presenter: `picks`, `start` once
/// the title is loaded, then `pick` for each change. A change is remembered for the title, for next
/// time.
public final class TrackPicks {
    private let state: MutableState<Picks> = mutableStateOf(
        Picks(versionId: nil, audioId: nil, subtitleId: nil)
    )

    public init() {}

    public var picks: Picks { state.value }

    public func start(_ picks: Picks) { state.value = picks }

    /// Picks `id` for `setting` on `item`.
    public func pick(
        _ item: MediaItem,
        _ setting: PlaybackSetting,
        _ id: String?,
        library: any LibraryRepository,
    ) {
        state.value = picks.with(setting, id, item.versions)
        remember(item, library: library)
    }

    /// Writes the picks down for the title. In a task of its own: it must not stop with the screen.
    public func remember(_ item: MediaItem, library: any LibraryRepository) {
        let choice = choiceOf(
            item.versions,
            versionId: picks.versionId,
            audioId: picks.audioId,
            subtitleId: picks.subtitleId,
        )
        // The repository finishes its own saves; one that fails only means the defaults next time.
        Task { try? await library.saveChoice(itemId: item.id, choice: choice) }
    }
}

/// This screen's `TrackPicks`, kept until it's popped.
public func rememberTrackPicks() -> TrackPicks {
    rememberRetained { TrackPicks() }
}

extension Picks {
    /// With `id` picked for `setting`: another version is another file, so it's back to that one's
    /// default tracks.
    func with(_ setting: PlaybackSetting, _ id: String?, _ versions: [MediaVersion]) -> Picks {
        var picks = self
        switch setting {
            case .version:
                if let version = versions.first(where: { $0.id == id }) {
                    picks = Picks(
                        versionId: version.id,
                        audioId: version.defaultAudio()?.id,
                        subtitleId: version.defaultSubtitle()?.id,
                    )
                }
            case .audio:
                if let id { picks.audioId = id }
            case .subtitles:
                picks.subtitleId = id
        }
        return picks
    }
}
