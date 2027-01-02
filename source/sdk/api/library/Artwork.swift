/// An item's pictures, as URLs ready to load, using only the kinds both Jellyfin and Plex have. Any
/// can be nil: the server has none of that kind for this item.
///
/// | here     | Jellyfin                                | Plex                            |
/// |----------|-----------------------------------------|---------------------------------|
/// | poster   | Primary (episode: its series' Primary)  | thumb (episode: grandparentThumb) |
/// | backdrop | Backdrop, else the parent's             | art, else grandparentArt        |
/// | thumb    | Thumb (episode: its own Primary)        | thumb of an episode             |
/// | logo     | Logo, else the parent's                 | Image type "clearLogo"          |
/// | banner   | Banner                                  | banner                          |
///
/// Left out, Jellyfin only: Box, BoxRear, Disc, Art (clear art), Screenshot, Menu, Chapter.
///
/// Pick by shape rather than by kind: `tall` for a poster card, `wide` for a spotlight or
/// background. They fall back through the other kinds, so a card still gets a picture when the
/// server has no backdrop (or no poster) for the item.
public struct Artwork: Hashable, Sendable {
    /// Portrait, 2:3, with the title on it: the classic poster.
    public var poster: String?
    /// Landscape, 16:9, no text: made to sit behind other things.
    public var backdrop: String?
    /// Landscape, 16:9, may have the title on it: an episode still or a "landscape poster".
    public var thumb: String?
    /// The title as a transparent picture, to lay over a backdrop.
    public var logo: String?
    /// Very wide strip (about 5.4:1) with the title. Mostly shows.
    public var banner: String?
    /// The poster's average colour (0xRRGGBB), known without loading it: from the server's blurhash
    /// (Jellyfin). Nil when the server doesn't say (Plex): sample the picture instead.
    public var posterColor: Int?

    public init(
        poster: String? = nil,
        backdrop: String? = nil,
        thumb: String? = nil,
        logo: String? = nil,
        banner: String? = nil,
        posterColor: Int? = nil,
    ) {
        self.poster = poster
        self.backdrop = backdrop
        self.thumb = thumb
        self.logo = logo
        self.banner = banner
        self.posterColor = posterColor
    }

    /// For a portrait card: the poster, else whatever there is.
    public var tall: String? { poster ?? thumb ?? backdrop }

    /// For a landscape card or background: the backdrop, else the thumb, else the poster (cropped).
    public var wide: String? { backdrop ?? thumb ?? poster }

    /// No pictures at all (tests, previews).
    public static let none = Artwork()
}
