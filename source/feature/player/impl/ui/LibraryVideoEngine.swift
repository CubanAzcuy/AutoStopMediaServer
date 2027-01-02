import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideo

/// The video library's engine (Media3 on Android, AetherEngine on Apple, libmpv on Linux) as the
/// player asks for it.
final class LibraryVideoEngine: VideoEngine {
    let player: any VideoPlayerEngine
    /// Where it was last asked to be: what `positionMs` says until the player knows.
    private var requestedMs: Int64 = 0
    /// What was last asked: what `playWhenReady` says while it loads.
    private var askedToPlay = true

    init(_ player: any VideoPlayerEngine) { self.player = player }

    var positionMs: Int64 {
        let snapshot = player.snapshot.value
        let knows =
            snapshot.durationMs > 0 || snapshot.state == .playing || snapshot.state == .paused
            || snapshot.state == .ended
        return knows ? snapshot.positionMs : requestedMs
    }

    var bufferedMs: Int64 { player.snapshot.value.bufferedMs }
    var needsTap: Bool { player.snapshot.value.needsTap }
    var trouble: StreamTrouble? {
        switch player.snapshot.value.trouble {
            case nil: nil
            case .network: .network
            case .server: .server
            case .frames: .frames
        }
    }
    var roomBps: Int? { player.snapshot.value.roomBps }
    var stats: StreamStats? { player.snapshot.value.stats.map { streamStats($0) } }

    func setStatsWatched(_ on: Bool) { player.setStatsWatched(on) }

    private func streamStats(_ from: PlaybackStats) -> StreamStats {
        var stats = StreamStats(
            width: from.width,
            height: from.height,
            bitrate: from.bitrate,
            speed: from.speed,
            frames: from.frames,
            droppedFrames: from.droppedFrames,
            loadedSeconds: from.loadedSeconds,
        )
        stats.decoder = from.decoder
        stats.framesPerSecond = from.framesPerSecond
        stats.loadErrors = from.loadErrors
        stats.keepsUp = from.keepsUp
        stats.videoCodec = from.videoCodec
        stats.audioCodec = from.audioCodec
        stats.waitMs = from.waitMs
        stats.loadMs = from.loadMs
        stats.arrivalBitrate = from.arrivalBitrate
        stats.openRequests = from.openRequests
        stats.loadingMs = from.loadingMs
        stats.firstPictureMs = from.firstPictureMs
        stats.pixelRatio = from.pixelRatio
        stats.pauses = from.pauses.map { pauses in
            pauses.map {
                StreamPause(
                    atSeconds: $0.atSeconds,
                    lengthMs: $0.lengthMs,
                    aheadBeforeSeconds: $0.aheadBeforeSeconds,
                    waitedFor: StreamPause.Cause(rawValue: $0.waitedFor.rawValue) ?? .data,
                )
            }
        }
        return stats
    }

    var status: VideoStatus {
        switch player.snapshot.value.state {
            case .idle: .idle
            case .buffering: .buffering
            case .playing: .playing
            case .paused: .paused
            case .ended: .ended
            case .failed(let error): .failed(error)
        }
    }

    var playWhenReady: Bool {
        switch player.snapshot.value.state {
            case .paused: false
            case .playing: true
            default: askedToPlay
        }
    }

    var tracks: [VideoEngineTrack] {
        player.snapshot.value.tracks.map { track in
            let kind: VideoEngineTrack.Kind =
                switch track.kind {
                    case .video: .video
                    case .audio: .audio
                    case .subtitle: .subtitle
                }
            return VideoEngineTrack(
                id: track.id,
                kind: kind,
                label: track.label,
                isSelected: track.isSelected,
                language: track.language,
                codec: track.codec,
                channels: track.channels,
                isDefault: track.isDefault,
                isForced: track.isForced,
                fileID: track.fileID,
                isExternal: track.isExternal,
            )
        }
    }

    var subtitleText: String {
        player.snapshot.value.cues.map(\.text).filter { !$0.isEmpty }.joined(separator: "\n")
    }

    func open(_ source: VideoSource) {
        requestedMs = source.startPositionMs
        askedToPlay = true
        player.open(media(source))
    }

    func switchTo(_ source: VideoSource) { player.switchTo(media(source)) }

    private func media(_ source: VideoSource) -> MediaSource {
        let files =
            source.subtitle.map {
                [
                    SubtitleFile(
                        $0.url,
                        mimeType: $0.mimeType,
                        language: $0.language ?? "",
                        label: $0.id,
                    )
                ]
            } ?? []
        return MediaSource(
            source.url,
            headers: source.headers,
            startPositionMs: source.startPositionMs,
            title: source.title,
            mimeType: source.isHls ? "application/x-mpegURL" : "",
            subtitles: files,
        )
    }

    func play() {
        askedToPlay = true
        player.play()
    }

    func pause() {
        askedToPlay = false
        player.pause()
    }

    func seek(toMs: Int64, exact: Bool) {
        requestedMs = toMs
        player.seek(toMs: toMs, exact: exact)
    }

    func setSpeed(_ speed: Float) { player.setSpeed(speed) }
    func setMuted(_ muted: Bool) { player.setMuted(muted) }
    func setSessionGoesBack(_ on: Bool) { player.setSessionGoesBack(on) }
    func selectAudio(_ trackId: String) { player.selectTrack(.audio, id: trackId) }
    func selectSubtitle(_ trackId: String?) { player.selectTrack(.subtitle, id: trackId) }
    func release() { player.release() }
}
