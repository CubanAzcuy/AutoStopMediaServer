import CoreNavigation
import CorePresenter
import CoreUILogic
import DataEmailApi
import DataLibraryApi
import FeatureMainApi
import FeaturePlayerApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

// The stats over the video: whether they are open, and what they say.
extension PlayerPresenter {
    func showStats(_ open: Bool, held: PlayerKept) {
        statsMemory.open = open
        held.statsOpen.value = open
    }

    /// The Quality choice, where there is one, and the facts for the stats while they are open.
    func addQualityAndStats(
        to shown: inout NowPlaying,
        _ item: MediaItem,
        _ playing: PlaybackStream,
        held: PlayerKept,
    ) {
        let kept = held.kept.value
        let picks = kept.streams.picks
        let version = versionOf(item, picks)
        if hasQualities(kept.streams.offered) {
            shown.quality = QualityShown(
                wish: kept.wish,
                how: how(playing, format: fileFormat(version, audioId: picks.audioId)),
            )
        }
        if held.statsOpen.value {
            shown.stats = StatsFacts(
                stream: playing,
                version: version,
                audioId: picks.audioId,
                answerMs: kept.answerMs,
                steps: kept.steps,
            )
        }
    }
}
