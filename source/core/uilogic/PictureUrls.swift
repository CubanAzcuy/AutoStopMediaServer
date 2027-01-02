// A server's picture address asked for at the size it is shown at: a poster cell is about 110
// points wide on a phone, and the server's own picture can be many times that, to be downloaded,
// decoded and uploaded while scrolling.

/// The largest a picture is shown, in pixels.
public struct PictureSize: Equatable, Sendable {
    public var width: Int
    public var height: Int
    /// The server must keep the picture's see-through parts (a logo), and may not cut it: the
    /// picture fits inside the size. Otherwise it covers the size, as the card crops it.
    public var fitsInside: Bool

    public init(width: Int, height: Int, fitsInside: Bool = false) {
        self.width = width
        self.height = height
        self.fitsInside = fitsInside
    }

    /// A 2:3 card: three across a phone, or the widest of a window's grid.
    public static let poster = PictureSize(width: 400, height: 600)
    /// A 16:9 card: continue watching, a widened poster.
    public static let wide = PictureSize(width: 720, height: 405)
    /// A spotlight card.
    public static let backdrop = PictureSize(width: 1440, height: 810)
    /// The poster in the window of a tape's spine: 48 points wide on the widest, so three pixels to
    /// a point on any screen.
    public static let spine = PictureSize(width: 160, height: 240)
    /// Title art down a tape's spine.
    public static let logo = PictureSize(width: 400, height: 200, fitsInside: true)
}

/// `url` asking for no more than `size`. Jellyfin's picture addresses (`/Items/{id}/Images/…`) take
/// the size as more of their query; Plex's pictures (`/library/metadata/…`) go through its photo
/// transcoder. Any other address is returned as it is.
public func sizedPictureUrl(_ url: String?, _ size: PictureSize) -> String? {
    guard let url else { return nil }
    let parts = url.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
    let address = String(parts[0])
    if address.contains("/Items/") && address.contains("/Images/") {
        let names = size.fitsInside ? ("maxWidth", "maxHeight") : ("fillWidth", "fillHeight")
        return url + (parts.count > 1 ? "&" : "?")
            + "\(names.0)=\(size.width)&\(names.1)=\(size.height)"
    }
    guard let split = indexOfLibraryPath(address) else { return url }
    let base = address[..<split]
    let path = String(url[split...])
    let format = size.fitsInside ? "&format=png" : ""
    let minimum = size.fitsInside ? 0 : 1
    return
        """
        \(base)/photo/:/transcode?width=\(size.width)&height=\(size.height)\
        &minSize=\(minimum)&upscale=0\(format)&url=\(percentEncoded(path))
        """
}

/// Where Plex's path to one of its own pictures starts in `address`.
private func indexOfLibraryPath(_ address: String) -> String.Index? {
    let marker = "/library/metadata/"
    var index = address.startIndex
    while index < address.endIndex {
        if address[index...].hasPrefix(marker) { return index }
        index = address.index(after: index)
    }
    return nil
}

/// `text` as a query value: everything but letters, digits and `-._~` escaped.
private func percentEncoded(_ text: String) -> String {
    let digits = Array("0123456789ABCDEF")
    var encoded = ""
    for byte in text.utf8 {
        let character = Character(UnicodeScalar(byte))
        if byte < 128 && (character.isLetter || character.isNumber || "-._~".contains(character)) {
            encoded.append(character)
        } else {
            encoded.append("%")
            encoded.append(digits[Int(byte >> 4)])
            encoded.append(digits[Int(byte & 15)])
        }
    }
    return encoded
}
