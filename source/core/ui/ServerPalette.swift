import CoreUILogic

extension GeometricPalette {
    /// The drawn background's colours, as the Kotlin app's: Jellyfin and the app itself purple, Plex grey to black with Plex's yellows
    /// and oranges.
    public var scenePalette: ScenePalette {
        switch self {
            case .purple: .purple
            case .plex: .plex
        }
    }
}
