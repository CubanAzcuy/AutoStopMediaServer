import SwiftMultiplatformNavigation

/// Every saved account in one list: each row a server (its type and name) and a user on it.
/// Picking one signs that user in and opens Home; the last row adds a server.
public struct Accounts: NavKey { public init() {} }
