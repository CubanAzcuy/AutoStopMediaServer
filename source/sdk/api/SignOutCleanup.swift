/// What else goes when an owner signs out by choice. Each platform's start says which
/// (`source/app/<platform>`).
public protocol SignOutCleanup: Sendable {
    func ownerSignedOut(baseUrl: String) async
}

/// An app of its own keeps its saved sign-ins.
public struct KeepsSavedSignIns: SignOutCleanup {
    public init() {}

    public func ownerSignedOut(baseUrl: String) async {}
}
