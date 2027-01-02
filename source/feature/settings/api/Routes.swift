import SwiftMultiplatformNavigation

/// The settings screen, opened from the shell, or from the server screens before anyone has signed
/// in.
public struct Settings: NavKey { public init() {} }

/// Credits for art and the open-source libraries the app uses, with their licenses.
public struct Attributions: NavKey { public init() {} }
