package gives.robert.lgtv.ui.glass

/**
 * Each picture's colours once worked out, by a key that says which picture (its address). Small
 * (~100 bytes each) and capped: past [max] pictures, the one used longest ago is dropped. Safe to use from any thread.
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
}