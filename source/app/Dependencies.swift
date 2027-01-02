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

/// The client of the app's own calls, as the platform makes them (`source/app/<platform>`).
@Instantiable(fulfillingAdditionalTypes: [HttpClient.self])
public struct AppHttp: HttpClient, Instantiable {
    private let client = platformHttpClient()

    public init() {}

    public func exchange(_ request: HttpRequest) async throws -> HttpExchange {
        try await client.exchange(request)
    }
}

@Instantiable
extension AppIdentity: Instantiable {
    /// The platform and the device from the platform's folder: android, apple, linux or web.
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
    /// Read from the platform's folder: android, apple, linux or web.
    public static func instantiate() -> DevicePlayback { platformDevicePlayback() }
}

@Instantiable
extension DatabaseFile: Instantiable {
    public static func instantiate() -> DatabaseFile {
        do { return try DatabaseFile.standard() } catch {
            fatalError("No place for the database: \(error)")
        }
    }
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
