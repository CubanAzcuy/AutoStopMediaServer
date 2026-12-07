package gives.robert.lgtv.ui.glass

/**
 * Each item's colours once worked out, by item id. Small (~100 bytes an item) and capped: past
 * [max] items, the one used longest ago is dropped. Safe to use from any thread.
 */
class BackdropColorCache(private val max: Int = 500) {

    // accessOrder = true: reading an entry moves it to the end, so the first entry is always the
    // least recently used. removeEldestEntry drops it once we're over the cap.
    private val map = object : LinkedHashMap<String, GlassColors>(64, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, GlassColors>) = size > max
    }

    @Synchronized
    operator fun get(id: String): GlassColors? = map[id]

    @Synchronized
    operator fun set(id: String, colors: GlassColors) {
        map[id] = colors
    }

    /** Forget everything (when the user switches: another user's items). */
    @Synchronized
    fun clear() = map.clear()
}