/// What the app needs a secret for. A web build holds none: everyone who opens the page could read
/// it.
public enum KeyedService: Sendable {
    case gemini, traktClientId, traktClientSecret, apify, reportEmailAddress, reportEmailPassword
}

/// Where an app that has no key built in gets the key of an outside service. The other platforms
/// have theirs written into the build; the web asks here. A helper behind the user's own sign-in
/// answers here if it hands keys out. If it makes the calls itself, so that no key reaches the
/// browser, it stands behind the service's own protocol instead (GeminiModel, TraktApi,
/// CommonSenseApi, EmailSender).
public protocol ServiceKeys: Sendable {
    /// nil: not available.
    func key(for service: KeyedService) -> String?
}

/// No helper yet: nothing is available, and features that need a key say so or stay hidden.
public struct NoServiceKeys: ServiceKeys {
    public init() {}

    public func key(for service: KeyedService) -> String? { nil }
}
