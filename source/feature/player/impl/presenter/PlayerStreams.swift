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

// Reading the server's answers: which streams are offered, which plays, and when the server has to
// be asked again.
extension PlayerPresenter {
    /// The server's answer: the first plays, unless one is the same kind as `keep` (what was
    /// playing before a pick).
    func streamsOf(
        _ answer: ApiResult<[PlaybackStream]>,
        _ title: MediaItem,
        _ picks: Picks,
        kind: ServerKind,
        keep: PlaybackStream? = nil,
    ) -> Streams {
        let fromServer = needsServerStream(title, picks, kind: kind)
        var offered = streams(in: answer)
        let page = !launch.engines.sendsLoginWithFiles
        if page {
            // A page sends no login with a file: it is played where the server needs none
            // (Jellyfin) and puts the file first, which says this browser plays it. With nothing
            // else it stays, and the player says it can't.
            let playable = offered.enumerated()
                .filter {
                    $0.element.method != .directPlay || $0.element.headers.isEmpty
                        || (kind == .jellyfin && $0.offset == 0)
                }
                .map(\.element)
            if !playable.isEmpty { offered = playable }
        }
        if fromServer {
            offered =
                offered.filter { $0.method != .directPlay }
                + offered.filter { $0.method == .directPlay }
        }
        let wanted = fromServer && keep?.method == .directPlay ? nil : keep
        // On a page always the server's order: what it puts first depends on the picks.
        let same =
            page
            ? nil
            : offered.firstIndex { $0.method == wanted?.method && $0.format == wanted?.format }
        return Streams(offered: offered, selected: same ?? 0, picks: picks)
    }

    /// The server's new answer, keeping `playing` (the file as it is, with its play session) in the
    /// file's place.
    func renewed(_ answer: ApiResult<[PlaybackStream]>, _ playing: PlaybackStream, _ picks: Picks)
        -> Streams
    {
        let fresh = streams(in: answer).map { $0.method == .directPlay ? playing : $0 }
        let offered = fresh.contains(playing) ? fresh : [playing] + fresh
        return Streams(
            offered: offered,
            selected: offered.firstIndex(of: playing) ?? 0,
            picks: picks,
        )
    }

    func streams(in answer: ApiResult<[PlaybackStream]>) -> [PlaybackStream] {
        if case .content(let streams) = answer { streams } else { [] }
    }

    /// Whether the playing file can simply play `picks` after `setting` changed: the same version,
    /// directly played.
    func switchesInPlace(
        _ title: MediaItem,
        _ setting: PlaybackSetting,
        _ picks: Picks,
        _ streams: Streams,
        kind: ServerKind,
    ) -> Bool {
        setting != .version && (setting != .audio || launch.engines.switchesFileSound)
            && streams.playing?.method == .directPlay && streams.picks.versionId == picks.versionId
            && !needsServerStream(title, picks, kind: kind)
    }

    func hasUnloadableSubtitles(_ title: MediaItem, _ picks: Picks) -> Bool {
        guard let subtitles = subtitlesOf(title, picks) else { return false }
        return subtitles.isExternal && subtitles.toSidecar() == nil
    }

    func subtitlesOf(_ title: MediaItem, _ picks: Picks) -> SubtitleTrack? {
        versionOf(title, picks)?.subtitles.first { $0.id == picks.subtitleId }
    }

    /// The picked subtitle file to load with a directly played stream (a server stream brings its
    /// own). Where no file is played (a web page), a Jellyfin stream gets the file beside it: for
    /// that device it sends text subtitles as files.
    func sidecarOf(_ title: MediaItem?, _ streams: Streams, kind: ServerKind) -> SidecarSubtitle? {
        guard let title, let playing = streams.playing else { return nil }
        let subtitles = subtitlesOf(title, streams.picks)
        let beside = !launch.engines.sendsLoginWithFiles && kind == .jellyfin
        if let subtitles, drawnFromItsFile(subtitles, kind: kind) {
            // Not over a picture the server has put them into already (it does where it can't cut
            // the track out).
            let burnedIn =
                playing.method != .directPlay
                && playing.url.lowercased().contains("subtitlemethod=encode")
            return burnedIn ? nil : subtitles.toPgsSidecar()
        }
        guard playing.method == .directPlay || (beside && subtitles?.isPicture != true) else {
            return nil
        }
        return subtitles?.toSidecar()
    }

    /// A PGS track the player draws from a file of its own.
    func drawnFromItsFile(_ subtitles: SubtitleTrack, kind: ServerKind) -> Bool {
        kind == .jellyfin && launch.engines.drawsPgsFiles && subtitles.picturesUrl != nil
    }

    func versionOf(_ title: MediaItem, _ picks: Picks) -> MediaVersion? {
        title.versions.first { $0.id == picks.versionId } ?? title.versions.first
    }

    /// Why playback stopped, in plain words. The player's own error is never shown: it may name the
    /// server.
    func failureText(_ error: String) -> String {
        let code = String(error.prefix { $0 != ":" })
        if code == "ERROR_CODE_IO_BAD_HTTP_STATUS" || code == "ERROR_CODE_IO_FILE_NOT_FOUND" {
            return "The server couldn't send this"
        }
        if code == "ERROR_CODE_TIMEOUT" || code.hasPrefix("ERROR_CODE_IO_") {
            return launch.engines.unansweredText
        }
        let playing = [
            "ERROR_CODE_PARSING_", "ERROR_CODE_DECODER_", "ERROR_CODE_DECODING_",
            "ERROR_CODE_AUDIO_", "ERROR_CODE_DRM_",
        ]
        if playing.contains(where: { code.hasPrefix($0) }) {
            return "This file can't be played on this device"
        }
        return "Playback stopped unexpectedly"
    }

    func settingName(_ setting: PlaybackSetting) -> String {
        switch setting {
            case .version: "version"
            case .audio: "audio"
            case .subtitles: "subtitles"
        }
    }

    /// Why nothing can play, or nil.
    func problemOf(_ answer: ApiResult<[PlaybackStream]>) -> String? {
        switch answer {
            case .error(let error): error.message
            case .content(let streams):
                streams.isEmpty ? "The server has no way to play this here" : nil
        }
    }
}
