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

// Which version, audio and subtitles play: a pick, and asking the server about it.
extension PlayerPresenter {
    func asksAboutPicks(_ scene: PlayerScene) {
        let held = scene.held
        WhileSetEffect(held.asking.value) { request in
            await ask(
                request,
                loader: scene.loader,
                held: held,
                tracks: scene.tracks,
                kind: scene.active.kind,
            )
        }
    }

    func pickOption(_ setting: PlaybackSetting, _ id: String?, _ scene: PlayerScene) {
        let held = scene.held
        let kept = held.kept.value
        let kind = scene.active.kind
        if let title = kept.item {
            scene.tracks.pick(title, setting, id, library: scene.session.repository)
            let picks = scene.tracks.picks
            if picks != kept.streams.picks {
                // A directly played file has every track: another one needs no new stream.
                let switched = switchesInPlace(title, setting, picks, kept.streams, kind: kind)
                if switched {
                    held.kept.value.streams.picks = picks
                    if let player = scene.controller.value,
                        let now = reportOf(held.kept.value, player)
                    {
                        scene.reporter.changed(now)
                    }
                }
                held.asking.value = Asking(picks: picks, setting: setting, switched: switched)
            } else if held.asking.value?.switched == false {
                // Back to what's playing before the answer came.
                held.asking.value = nil
            }
        }
    }
}
