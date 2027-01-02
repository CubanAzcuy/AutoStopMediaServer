/// A picture's address, and the headers its server wants with the request. A token is in the
/// headers, never in the address.
public struct PictureSource: Hashable, Sendable {
    public var url: String
    public var headers: [String: String]

    public init(url: String, headers: [String: String] = [:]) {
        self.url = url
        self.headers = headers
    }
}

/// A picture that has been had: `address` is what shows it, and holds nothing secret. It works
/// until the picture is released.
public struct FetchedPicture: Hashable, Sendable {
    public var address: String
    /// How much of the cache's limit it takes.
    public var bytes: Int

    public init(address: String, bytes: Int) {
        self.address = address
        self.bytes = bytes
    }
}

/// How a platform gets a picture that needs headers.
public protocol PictureFetcher: AnyObject {
    /// Throws when it can't be had. Cancelling the task ends the request.
    @MainActor func fetch(_ source: PictureSource) async throws -> FetchedPicture
    /// Lets go of what `fetch` made.
    @MainActor func release(_ picture: FetchedPicture)
}
