import _StringProcessing

/// A typed server address made usable: trims spaces and trailing slashes, and adds `http://` when there's no scheme (people type
/// `192.168.1.20:8096`). Home servers are usually plain http.
public func normalizeServerAddress(_ address: String) -> String {
    var trimmed = address.trimmed
    while trimmed.hasSuffix("/") { trimmed.removeLast() }
    return trimmed.contains("://") ? trimmed : "http://\(trimmed)"
}
