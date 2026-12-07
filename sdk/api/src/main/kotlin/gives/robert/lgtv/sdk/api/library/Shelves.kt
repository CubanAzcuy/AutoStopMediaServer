package gives.robert.lgtv.sdk.api.library

/**
 * What a shelf is. The UI turns each key into its own (localized) title; the server only decides
 * which shelves there are and their order. Add a kind of shelf by adding a key.
 */
enum class ShelfKey {
    /** Part-way through, and next episodes (Jellyfin: resume items; Plex: On Deck). */
    CONTINUE_WATCHING,

    /** Newest in the libraries (Jellyfin: latest media; Plex: recently added). */
    LATEST,

    /** Episodes picked at random (a sub account's Home). */
    TV,

    /** Movies picked at random (a sub account's Home). */
    MOVIES,
}

/**
 * Shelves of items to show as cards, each [ShelfKey] at most once. Iteration order is display
 * order: build it with `buildMap` / `mapOf` (insertion-ordered). Shelves with no items are left out.
 */
typealias Shelves = Map<ShelfKey, List<MediaItem>>

/** [Shelves] from [shelves] in the order given, leaving out empty ones. */
fun shelvesOf(vararg shelves: Pair<ShelfKey, List<MediaItem>>): Shelves = buildMap {
    for ((key, items) in shelves) if (items.isNotEmpty()) put(key, items)
}
