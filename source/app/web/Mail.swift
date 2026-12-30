import DataEmailImpl
import SafeDI
import SwiftMultiplatformHttp

/// A web page opens no TCP connection, so there is no mail: the reports stay saved in this browser.
@Instantiable(fulfillingAdditionalTypes: [MailConnector.self])
public struct SecureMailConnector: MailConnector, Instantiable {
    public var available: Bool { false }

    public init() {}

    public func connect(host: String, port: Int) async throws -> any MailConnection {
        throw HttpError.network("a web page can't open a TCP connection")
    }
}
