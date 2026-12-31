import CoreStorageImpl
import DataEmailImpl
import Foundation
import IntegrationsCommonSenseImpl
import IntegrationsTraktImpl
import SafeDI
import SdkSession
import SwiftMultiplatformHttp

// How SafeDI makes what comes from elsewhere: `Dependencies.swift` as the other platforms have it, but for where the database is.

/// The version the servers are told.
private let appVersion = "0.1"
/// Its ending says what SwiftMultiplatformStorage wants of a preferences file.
private let commonSenseRunsFile = "common-sense-runs.preferences_pb"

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
    /// The terminal's own folder, never `DatabaseFile.standard()`: that is the desktop app's database.
    public static func instantiate() -> DatabaseFile { TerminalData.databaseFile }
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

/// The unfinished Common Sense lookups are noted beside the database.
@Instantiable(fulfillingAdditionalTypes: [CommonSenseRunStore.self])
extension PreferencesCommonSenseRunStore: Instantiable {
    public static func instantiate(databaseFile: DatabaseFile) -> PreferencesCommonSenseRunStore {
        let folder = URL(fileURLWithPath: databaseFile.path).deletingLastPathComponent()
        return PreferencesCommonSenseRunStore(path: folder.appendingPathComponent(commonSenseRunsFile).path)
    }
}
