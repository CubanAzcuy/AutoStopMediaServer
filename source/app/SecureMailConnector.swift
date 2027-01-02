import DataEmailImpl
import SafeDI
import SwiftMultiplatformHttp

/// Opens the connection to the mail server over TLS, with the server's certificate checked against
/// its name (`SecureSocket`).
@Instantiable(fulfillingAdditionalTypes: [MailConnector.self])
public struct SecureMailConnector: MailConnector, Instantiable {
    public var available: Bool { true }

    public init() {}

    public func connect(host: String, port: Int) async throws -> any MailConnection {
        SecureMailConnection(socket: try await SecureSocket.connect(host: host, port: port))
    }
}

/// One open connection to the mail server.
struct SecureMailConnection: MailConnection {
    let socket: SecureSocket

    func writeLine(_ line: String) async throws {
        try await socket.write(line + "\r\n")
    }

    func readLine() async throws -> String? {
        try await socket.readLine()
    }

    func close() async {
        socket.close()
    }
}
