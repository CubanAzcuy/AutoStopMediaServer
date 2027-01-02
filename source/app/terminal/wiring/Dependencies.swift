import CoreStorageImpl
import DataEmailImpl
import Foundation
import IntegrationsCommonSenseImpl
import IntegrationsTraktImpl
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformHttp

// How SafeDI makes what comes from elsewhere: `Dependencies.swift` as the other platforms have it,
// but for where the database is.

/// The version the servers are told.
private let appVersion = "0.1"

/// The client of the app's own calls.
@Instantiable(fulfillingAdditionalTypes: [HttpClient.self])
public struct AppHttp: HttpClient, Instantiable {
    private let client = PlatformHttp()

    public init() {}

    public func exchange(_ request: HttpRequest) async throws -> HttpExchange {
        try await client.exchange(request)
    }
}

/// The command can try every address, and keeps its saved sign-ins, as the other apps of their own
/// do.
@Instantiable(fulfillingAdditionalTypes: [ServerAddressRules.self])
extension EveryServerAddress: Instantiable {
    public static func instantiate() -> EveryServerAddress { EveryServerAddress() }
}

@Instantiable(fulfillingAdditionalTypes: [SignOutCleanup.self])
extension KeepsSavedSignIns: Instantiable {
    public static func instantiate() -> KeepsSavedSignIns { KeepsSavedSignIns() }
}

@Instantiable
extension AppIdentity: Instantiable {
    /// The platform and the device from the platform's folder: android, apple or linux.
    public static func instantiate() -> AppIdentity {
        AppIdentity(
            version: appVersion,
            platform: platformName(),
            deviceName: platformDeviceName(),
        )
    }
}

@Instantiable
extension DevicePlayback: Instantiable {
    /// Read from the platform's folder: android, apple or linux.
    public static func instantiate() -> DevicePlayback { platformDevicePlayback() }
}

@Instantiable
extension DatabaseFile: Instantiable {
    /// The terminal's own folder, never `DatabaseFile.standard()`: that is the desktop app's
    /// database.
    public static func instantiate() -> DatabaseFile { TerminalData.databaseFile }
}

// The keys of the outside services, written into the build by BuildKeysPlugin. A blank one turns
// its service off.

@Instantiable
extension TraktKeys: Instantiable {
    public static func instantiate() -> TraktKeys {
        TraktKeys(clientId: builtTraktClientId, clientSecret: builtTraktClientSecret)
    }
}

@Instantiable
extension CommonSenseKeys: Instantiable {
    public static func instantiate() -> CommonSenseKeys {
        CommonSenseKeys(apifyToken: builtApifyToken)
    }
}

@Instantiable
extension EmailKeys: Instantiable {
    public static func instantiate() -> EmailKeys {
        EmailKeys(address: builtReportsEmail, appPassword: builtReportsGmailAppPassword)
    }
}
