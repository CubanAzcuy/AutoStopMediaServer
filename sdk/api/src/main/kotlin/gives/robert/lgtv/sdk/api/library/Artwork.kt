package gives.robert.lgtv.sdk.api.library

/**
 * An item's pictures, as URLs ready to load, using only the kinds both Jellyfin and Plex have.
 * Any can be null: the server has none of that kind for this item.
 *
 * | here     | Jellyfin                              | Plex                          |
 * |----------|---------------------------------------|-------------------------------|
 * | poster   | Primary (episode: its series' Primary) | thumb (episode: grandparentThumb) |
 * | backdrop | Backdrop, else the parent's            | art, else grandparentArt      |
 * | thumb    | Thumb (episode: its own Primary)       | thumb of an episode           |
 * | logo     | Logo, else the parent's                | Image type "clearLogo"        |
 * | banner   | Banner                                 | banner                        |
 *
 * Left out, Jellyfin only: Box, BoxRear, Disc, Art (clear art), Screenshot, Menu, Chapter.
 *
 * Pick by shape rather than by kind: [tall] for a poster card, [wide] for a spotlight or
 * background. They fall back through the other kinds, so a card still gets a picture when the
 * server has no backdrop (or no poster) for the item.
 */
data class Artwork(
    /** Portrait, 2:3, with the title on it: the classic poster. */
    val poster: String? = null,
    /** Landscape, 16:9, no text: made to sit behind other things. */
    val backdrop: String? = null,
    /** Landscape, 16:9, may have the title on it: an episode still or a "landscape poster". */
    val thumb: String? = null,
    /** The title as a transparent picture, to lay over a backdrop. */
    val logo: String? = null,
    /** Very wide strip (about 5.4:1) with the title. Mostly shows. */
    val banner: String? = null,
    /**
     * The poster's average colour (0xRRGGBB), known without loading it: from the server's blurhash
     * (Jellyfin). Null when the server doesn't say (Plex): sample the picture instead.
     */
    val posterColor: Int? = null,
) {
    /** For a portrait card: the poster, else whatever there is. */
    val tall: String? get() = poster ?: thumb ?: backdrop

    /** For a landscape card or background: the backdrop, else the thumb, else the poster (cropped). */
    val wide: String? get() = backdrop ?: thumb ?: poster

    companion object {
        /** No pictures at all (tests, previews). */
        val None = Artwork()
    }
}
