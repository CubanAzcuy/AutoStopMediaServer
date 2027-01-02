import FeaturePlayerApi

/// What the player is doing, in a word with its sign.
func stateText(_ status: VideoStatus, _ nowPlaying: NowPlaying) -> String {
    if nowPlaying.ended { return "■ Ended" }
    if let scan = nowPlaying.scan { return scan.label }
    switch status {
        case .idle, .buffering: return "… Starting"
        case .playing: return "▶ Playing"
        case .paused: return "⏸ Paused"
        case .ended: return "■ Ended"
        case .failed: return "✕ Stopped"
    }
}
