/// Which headers go with a picture's request: the app's start says, the screens' picture loader
/// asks.
public enum PictureSigning {
    private nonisolated(unsafe) static var headers: @Sendable (String) -> [String: String] = { _ in
        [:]
    }

    public static func install(_ headers: @escaping @Sendable (String) -> [String: String]) {
        self.headers = headers
    }

    public static func source(_ url: String) -> PictureSource {
        PictureSource(url: url, headers: headers(url))
    }
}
