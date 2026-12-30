import FeaturePlayerApi

/// The option after the selected one, for when the playing stream fails or has no sound this box can play; nil when there's none left.
func nextStreamOption(_ options: [StreamOption]) -> Int? {
    let next = (options.firstIndex { $0.selected } ?? -1) + 1
    return next >= 1 && next < options.count ? next : nil
}

/// The next smaller option after the selected one, for when a stream comes slower than it plays; nil when there's none.
func smallerStreamOption(_ options: [StreamOption]) -> Int? {
    let selected = options.firstIndex { $0.selected } ?? -1
    return options.indices.first { $0 > selected && options[$0].smaller }
}

/// What to do about a stream in `status` with these `tracks`: move to the next of `options` when it fails, or when it has a picture and should
/// have sound but has none this box can play (no decoder, and the output can't take it as it is: the player leaves such tracks out). The
/// last option has nowhere to go: a failure of it is told.
func fallBack(status: VideoStatus, tracks: [VideoEngineTrack], hasAudio: Bool, options: [StreamOption]) -> PlayerEvent? {
    if case .failed(let error) = status {
        return nextStreamOption(options).map { .streamSelected($0) } ?? .playbackFailed(error)
    }
    guard hasAudio, tracks.contains(where: { $0.kind == .video }), !tracks.contains(where: { $0.kind == .audio }) else { return nil }
    return nextStreamOption(options).map { .streamSelected($0) }
}

/// What the presenter is told when the player goes from `before` to `now`: paused or playing again, the end, and leaving it.
func playbackEvents(from before: VideoStatus, to now: VideoStatus) -> [PlayerEvent] {
    if before == now { return [] }
    switch now {
    case .ended: return [.ended]
    case .playing: return [.replaying, .pausedChanged(false)]
    case .paused: return [.replaying, .pausedChanged(true)]
    case .buffering: return [.replaying]
    case .idle, .failed: return []
    }
}
