import CoreStorageApi
import CoreStorageImpl
import Foundation
import SdkApi
import SdkSession
import SwiftMultiplatformHttp
import XCTest

let den = "http://den.media.example"

/// Each save a moment later than the one before, so "last used" is in the order of saving.
final class Ticking: @unchecked Sendable {
    private let lock = NSLock()
    private var millis: Int64 = 0

    func next() -> Int64 {
        lock.withLock {
            millis += 1
            return millis
        }
    }
}

/// A sign-in manager on an in-memory database and a server that only answers what `reply` says.
struct SessionSetup {
    let servers: SqlServerStore
    let locks: SqlAccountLockStore
    let devices: SqlDeviceStore
    let http: FakeHttp
    let serverAuth = ServerAuth()
    let mediaApis: DefaultMediaApis
    let manager: DefaultSignInManager

    init(
        reply: @escaping @Sendable (HttpRequest) -> FakeHttp.Reply = { _ in
            FakeHttp.Reply("", status: 404)
        },
        cleanup: (SqlServerStore) -> any SignOutCleanup = { _ in KeepsSavedSignIns() },
    ) throws {
        let database = try StorageDatabase.inMemory()
        let ticking = Ticking()
        let now: @Sendable () -> Int64 = { ticking.next() }
        servers = SqlServerStore(storageDatabase: database, now: now)
        locks = SqlAccountLockStore(storageDatabase: database, now: now)
        devices = SqlDeviceStore(storageDatabase: database, now: now)
        http = FakeHttp { request in reply(request) }
        let identity = AppIdentity(version: "1.0", platform: "Linux", deviceName: "Test Box")
        mediaApis = DefaultMediaApis(
            http: http,
            deviceIdentity: DeviceIdentity(deviceStore: devices, appIdentity: identity),
            appIdentity: identity,
        )
        manager = DefaultSignInManager(
            mediaApis: mediaApis,
            serverStore: servers,
            accountLockStore: locks,
            serverAuth: serverAuth,
            signOutCleanup: cleanup(servers),
        )
    }

    /// Ana, then Rex (the one used last), both without a PIN.
    func saveUsers(kind: ServerKind = .jellyfin) async throws {
        try await servers.saveServer(baseUrl: den, kind: kind, name: "Den")
        try await servers.saveUser(
            baseUrl: den,
            userId: "u2",
            userName: "Second",
            imageUrl: nil,
            accessToken: "token-two",
        )
        try await servers.saveUser(
            baseUrl: den,
            userId: "u1",
            userName: "First",
            imageUrl: nil,
            accessToken: "token-one",
        )
    }

    func owner(_ userId: String, kind: ServerKind = .jellyfin) -> AccountSession {
        .owner(
            PrimaryAccountOwner(
                kind: kind,
                serverName: "Den",
                session: Session(
                    baseUrl: den,
                    accessToken: "token-\(userId)",
                    user: UserProfile(id: userId, name: userId, requiresPin: false),
                ),
            )
        )
    }

    func userIds() async throws -> [String] {
        try await servers.users(baseUrl: den).map(\.userId).sorted()
    }
}
