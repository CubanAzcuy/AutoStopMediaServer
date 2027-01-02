import CoreStorageApi
import SafeDI
import SdkApi

/// Who this device is to the servers: its `name` (the model: "Google TV Streamer") and an `id` made
/// from it on first run ("google-tv-streamer-3f9c…") and saved in the database, so it never
/// changes. Jellyfin keeps one sign-in per device id: two devices sending the same one sign each
/// other out.
@Instantiable
public final class DeviceIdentity: Instantiable, Sendable {
    @Received let deviceStore: any DeviceStore
    @Received let appIdentity: AppIdentity
    private let known = StateHolder<String?>(nil)

    public init(deviceStore: any DeviceStore, appIdentity: AppIdentity) {
        self.deviceStore = deviceStore
        self.appIdentity = appIdentity
    }

    public var name: String {
        appIdentity.deviceName.allSatisfy(\.isWhitespace)
            ? appIdentity.platform : appIdentity.deviceName
    }

    public var id: String {
        if let id = known.value { return id }
        let id = savedOrNewId()
        known.update { current in current = current ?? id }
        return known.value ?? id
    }

    /// The saved id; on first run a new one, saved. If the database can't be used, a new one for
    /// this run only.
    private func savedOrNewId() -> String {
        if let saved = (try? deviceStore.deviceId()) ?? nil { return saved }
        let made = idFor(name)
        try? deviceStore.saveDeviceId(made)
        return ((try? deviceStore.deviceId()) ?? nil) ?? made
    }

    /// "Google TV Streamer" → "google-tv-streamer-<random>".
    private func idFor(_ model: String) -> String {
        let words = model.lowercased()
            .split { character in !(character.isASCII && (character.isLetter || character.isNumber))
            }
        let prefix = words.isEmpty ? "hour-glass" : words.joined(separator: "-")
        return "\(prefix)-\(randomUUIDString())"
    }
}
