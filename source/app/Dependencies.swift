import CoreStorageImpl
import SafeDI
import SdkSession
import SwiftMultiplatformHttp

// How SafeDI makes what comes from elsewhere.

/// The version the servers are told.
private let appVersion = "0.1"

@Instantiable(fulfillingAdditionalTypes: [HttpClient.self])
extension PlatformHttp: @retroactive Instantiable {
    public static func instantiate() -> PlatformHttp { PlatformHttp() }
}

@Instantiable
extension AppIdentity: Instantiable {
    /// The platform and the device from the platform's folder: android, apple or linux.
    public static func instantiate() -> AppIdentity {
        AppIdentity(version: appVersion, platform: platformName(), deviceName: platformDeviceName())
    }
}

@Instantiable
extension DevicePlayback: Instantiable {
    /// Read from the platform's folder: android, apple or linux.
    public static func instantiate() -> DevicePlayback { platformDevicePlayback() }
}

@Instantiable
extension DatabaseFile: Instantiable {
    public static func instantiate() -> DatabaseFile {
        do { return try DatabaseFile.standard() } catch { fatalError("No place for the database: \(error)") }
    }
}
