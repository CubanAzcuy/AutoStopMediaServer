import SwiftMultiplatformUdp

/// Asks the local network which Jellyfin servers are on it, and hands over what comes back, unread.
public protocol ServerFinder: Sendable {
    /// Each answer's bytes as it arrives, until `window` is over.
    func answers(within window: Duration) -> AsyncStream<[UInt8]>
}

/// Broadcasts "who is JellyfinServer?" on UDP port 7359, as Jellyfin's own apps do.
/// On iPhone and iPad nothing is sent until Apple grants the app the multicast entitlement.
public struct NetworkServerFinder: ServerFinder {
    public init() {}

    public func answers(within window: Duration) -> AsyncStream<[UInt8]> {
        let packets = UdpSocket.ask(
            Array("who is JellyfinServer?".utf8),
            port: 7359,
            window: window,
        )
        return AsyncStream { continuation in
            let reading = Task {
                for await packet in packets { continuation.yield(packet.bytes) }
                continuation.finish()
            }
            continuation.onTermination = { _ in reading.cancel() }
        }
    }
}
