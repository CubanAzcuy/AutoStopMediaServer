import CorePresenter
import CoreUILogic
import DataLibraryApi
import SdkApi
import SwiftMultiplatformRuntime

/// Which version, audio and subtitles a title plays with, for a presenter: `picks`, `start` once the title is loaded, then `pick` for each
/// change. A change is remembered for the title, for next time.
final class TrackPicks {
    let state: MutableState<Picks> = mutableStateOf(Picks(versionId: nil, audioId: nil, subtitleId: nil))
    private let library: any LibraryRepository

    init(library: any LibraryRepository) { self.library = library }

    var picks: Picks { state.value }

    func start(_ picks: Picks) { state.value = picks }

    /// Picks `id` for `setting` on `item`.
    func pick(_ item: MediaItem, _ setting: PlaybackSetting, _ id: String?) {
        state.value = picks.with(setting, id, item.versions)
        remember(item)
    }

    /// Writes the picks down for the title. In a task of its own: it must not stop with the screen.
    func remember(_ item: MediaItem) {
        let choice = choiceOf(item.versions, versionId: picks.versionId, audioId: picks.audioId, subtitleId: picks.subtitleId)
        Task { [library] in try? await library.saveChoice(itemId: item.id, choice: choice) }
    }
}

/// This screen's `TrackPicks`, kept until it's popped.
func rememberTrackPicks(_ library: any LibraryRepository) -> TrackPicks {
    rememberRetained { TrackPicks(library: library) }
}

extension Picks {
    /// With `id` picked for `setting`: another version is another file, so it's back to that one's default tracks.
    func with(_ setting: PlaybackSetting, _ id: String?, _ versions: [MediaVersion]) -> Picks {
        var picks = self
        switch setting {
        case .version:
            if let version = versions.first(where: { $0.id == id }) {
                picks = Picks(versionId: version.id, audioId: version.defaultAudio()?.id, subtitleId: version.defaultSubtitle()?.id)
            }
        case .audio:
            if let id { picks.audioId = id }
        case .subtitles:
            picks.subtitleId = id
        }
        return picks
    }
}
