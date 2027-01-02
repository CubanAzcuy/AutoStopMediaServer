import SdkApi

/// The name of a kind of server, as its makers write it.
public func nameOf(_ kind: ServerKind) -> String {
    switch kind {
        case .jellyfin: "Jellyfin"
        case .plex: "Plex"
    }
}
