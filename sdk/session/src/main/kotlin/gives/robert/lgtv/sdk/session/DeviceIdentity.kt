package gives.robert.lgtv.sdk.session

import android.os.Build
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.storage.api.DeviceStore
import java.util.UUID

/**
 * Who this TV is to the servers: its [name] (the model: "Google TV Streamer", "SHIELD Android
 * TV") and an [id] made from it on first run ("google-tv-streamer-3f9c…") and saved in the
 * database ([store]), so it never changes. Jellyfin keeps one sign-in per device id: two TVs
 * sending the same one sign each other out.
 */
@SingleIn(AppScope::class)
@Inject
class DeviceIdentity(private val store: DeviceStore) {

    val name: String = Build.MODEL?.takeIf { it.isNotBlank() } ?: "Android TV"

    val id: String by lazy {
        store.deviceId() ?: idFor(name).also { made -> store.saveDeviceId(made) }
    }

    /** "Google TV Streamer" → "google-tv-streamer-<random>". */
    private fun idFor(model: String): String {
        val prefix = model.lowercase().replace(Regex("[^a-z0-9]+"), "-").trim('-').ifEmpty { "android-tv" }
        return "$prefix-${UUID.randomUUID()}"
    }
}
