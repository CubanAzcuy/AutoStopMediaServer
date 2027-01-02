/// What the viewer does in a show's list of episodes.
enum EpisodesEvent {
    case play(EpisodeRow)
    /// Play with the video shown the other way (in the terminal, or in the player's window), which
    /// is then the way Enter plays.
    case playTheOtherWay(EpisodeRow)
    /// Back to the list the show was opened from.
    case leave
}
