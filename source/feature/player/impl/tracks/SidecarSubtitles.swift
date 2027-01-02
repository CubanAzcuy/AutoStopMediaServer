import FeaturePlayerApi
import SdkApi

extension SubtitleTrack {
    /// This track as a file for the player to load; nil when it isn't one it can (no URL, or not
    /// text).
    func toSidecar() -> SidecarSubtitle? {
        guard let address = url else { return nil }
        // The URL's extension says what the server sends (Jellyfin converts); without one, the
        // file's codec.
        let path = address.prefix { $0 != "?" }
        let file = path.split(separator: "/").last ?? ""
        let parts = file.split(separator: ".")
        let fileExtension = parts.count > 1 ? String(parts.last ?? "") : ""
        guard let mimeType = subtitleMimeType(fileExtension) ?? subtitleMimeType(codec ?? "") else {
            return nil
        }
        return SidecarSubtitle(
            id: SidecarSubtitle.idPrefix + id,
            url: address,
            mimeType: mimeType,
            language: language,
            label: title,
        )
    }
}

extension SubtitleTrack {
    /// This PGS track as a file for a player that draws one; nil when the server gives none.
    func toPgsSidecar() -> SidecarSubtitle? {
        picturesUrl.map {
            SidecarSubtitle(
                id: SidecarSubtitle.idPrefix + id,
                url: $0,
                mimeType: "application/pgs",
                language: language,
                label: title,
            )
        }
    }
}

private func subtitleMimeType(_ format: String) -> String? {
    switch format.lowercased() {
        case "srt", "subrip": "application/x-subrip"
        case "vtt", "webvtt": "text/vtt"
        case "ass", "ssa": "text/x-ssa"
        default: nil
    }
}
