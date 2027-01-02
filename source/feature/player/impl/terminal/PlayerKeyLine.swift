/// The bottom line of the player's screen: the keys that do something now.
func playerKeyLine(_ state: PlayerState) -> String {
    guard let nowPlaying = state.nowPlaying else {
        return state.canRetry ? "r retry · esc back" : "esc back"
    }
    var keys = ["space pause", "←→ 10 s"]
    if nowPlaying.hasPreviousEpisode || nowPlaying.hasNextEpisode { keys.append("p n episode") }
    if nowPlaying.settings.audio?.changeable == true { keys.append("a audio") }
    if nowPlaying.settings.subtitles?.changeable == true { keys.append("s subtitles") }
    return (keys + ["q stop"]).joined(separator: " · ")
}
