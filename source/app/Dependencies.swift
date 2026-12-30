import CoreStorageImpl
import DataEmailImpl
import IntegrationsCommonSenseImpl
import IntegrationsTraktImpl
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
    /// The platform and the device from the platform's folder: android, apple, linux or web.
    public static func instantiate() -> AppIdentity {
        AppIdentity(version: appVersion, platform: platformName(), deviceName: platformDeviceName())
    }
}

@Instantiable
extension DevicePlayback: Instantiable {
    /// Read from the platform's folder: android, apple, linux or web.
    public static func instantiate() -> DevicePlayback { platformDevicePlayback() }
}

@Instantiable
extension DatabaseFile: Instantiable {
    public static func instantiate() -> DatabaseFile {
        do { return try DatabaseFile.standard() } catch { fatalError("No place for the database: \(error)") }
    }
}

// The keys of the outside services, written into the build by BuildKeysPlugin. A blank one turns its service off.

@Instantiable
extension TraktKeys: Instantiable {
    public static func instantiate() -> TraktKeys {
        TraktKeys(clientId: builtTraktClientId, clientSecret: builtTraktClientSecret)
    }
}

@Instantiable
extension CommonSenseKeys: Instantiable {
    public static func instantiate() -> CommonSenseKeys { CommonSenseKeys(apifyToken: builtApifyToken) }
}

@Instantiable
extension EmailKeys: Instantiable {
    public static func instantiate() -> EmailKeys {
        EmailKeys(address: builtReportsEmail, appPassword: builtReportsGmailAppPassword)
    }
}
