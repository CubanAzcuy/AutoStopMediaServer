#if canImport(Darwin)
import Darwin
import Foundation
import SdkSession
import SwiftMultiplatformHttp
import XCTest

/// A server on 127.0.0.1 that answers with the logins it was sent, and sends "/away" on to another
/// name of itself, "/here" to the same.
private final class RedirectingServer: @unchecked Sendable {
    let port: UInt16
    private let listening: Int32

    init() throws {
        let opened = socket(AF_INET, SOCK_STREAM, 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let isListening = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(opened, $0, length) == 0 && listen(opened, 8) == 0
                    && getsockname(opened, $0, &length) == 0
            }
        }
        guard isListening else { throw NSError(domain: "RedirectingServer", code: Int(errno)) }
        listening = opened
        port = UInt16(bigEndian: address.sin_port)
        Thread.detachNewThread { [port] in
            while true {
                let connection = accept(opened, nil, nil)
                if connection < 0 { break }
                Self.answer(connection, port)
                close(connection)
            }
        }
    }

    func stop() {
        shutdown(listening, SHUT_RDWR)
        close(listening)
    }

    private static func answer(_ connection: Int32, _ port: UInt16) {
        var received: [UInt8] = []
        var buffer = [UInt8](repeating: 0, count: 4096)
        while !String(decoding: received, as: UTF8.self).contains("\r\n\r\n") {
            let count = recv(connection, &buffer, buffer.count, 0)
            if count <= 0 { return }
            received += buffer[..<count]
        }
        let lines = String(decoding: received, as: UTF8.self).components(separatedBy: "\r\n")
        let path = lines[0].components(separatedBy: " ")[1]
        var reply = "HTTP/1.1 302 Found\r\nConnection: close\r\nContent-Length: 0\r\nLocation: "
        if path == "/away" {
            reply += "http://localhost:\(port)/end\r\n\r\n"
        } else if path == "/here" {
            reply += "/end\r\n\r\n"
        } else {
            let logins = lines.dropFirst().map { $0.lowercased() }
                .filter { $0.hasPrefix("x-plex-token") || $0.hasPrefix("authorization") }
            let body = logins.sorted().joined(separator: ", ")
            reply =
                "HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Length: \(body.utf8.count)\r\n\r\n"
                + body
        }
        _ = reply.withCString { send(connection, $0, strlen($0), 0) }
    }
}

final class LoginRedirectTests: XCTestCase {
    private func sent(_ path: String, _ server: RedirectingServer) async throws -> String {
        var request = HttpRequest("http://127.0.0.1:\(server.port)\(path)")
        request.headers.add("X-Plex-Token", "token-placeholder")
        request.headers.add("Authorization", "token-placeholder")
        let answer = try await PlatformHttp().send(request.keepingLoginAtHome())
        return String(decoding: answer.body, as: UTF8.self)
    }

    func testALoginDoesNotFollowARedirectToAnotherServer() async throws {
        let server = try RedirectingServer()
        defer { server.stop() }
        let away = try await sent("/away", server)
        XCTAssertEqual(away, "")
        let here = try await sent("/here", server)
        XCTAssertEqual(here, "authorization: token-placeholder, x-plex-token: token-placeholder")
    }
}
#endif
