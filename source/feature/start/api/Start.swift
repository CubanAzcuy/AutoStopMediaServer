import SwiftMultiplatformNavigation

/// The first screen the app opens on: the boot animation, while the startup checks run.
public struct Start: NavKey { public init() {} }

/// Where the app goes once the start screen is done. The app maps each to a screen.
public enum StartDestination: Equatable, Sendable {
    /// No saved servers: add one.
    case addServer
    /// Saved servers, but not signed in to one: pick an account.
    case accounts
    /// Signed in: straight to Home.
    case home
}
