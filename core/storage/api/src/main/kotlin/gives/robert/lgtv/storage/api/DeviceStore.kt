package gives.robert.lgtv.storage.api

/**
 * This TV's saved device id: one row. Not suspending: it's read once, when the first server
 * client is made (a tiny read). Making the id is sdk/session's (DeviceIdentity).
 */
interface DeviceStore {
    fun deviceId(): String?

    /** Saves [id] unless one is already saved (the first one stays). */
    fun saveDeviceId(id: String)
}
