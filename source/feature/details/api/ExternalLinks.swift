/// Opens links that leave the app (a trailer hosted elsewhere).
public protocol ExternalLinks {
    /// Opens `url`; false when no app on the box can open it.
    func open(_ url: String) -> Bool
}
