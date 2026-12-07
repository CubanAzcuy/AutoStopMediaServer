package gives.robert.lgtv.testing

import gives.robert.lgtv.storage.api.DeviceStore

/** [DeviceStore] in memory. */
class FakeDeviceStore(var saved: String? = null) : DeviceStore {
    override fun deviceId(): String? = saved

    override fun saveDeviceId(id: String) {
        if (saved == null) saved = id
    }
}
