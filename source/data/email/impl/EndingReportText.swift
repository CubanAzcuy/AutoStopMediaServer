import CoreBasics
import CoreStorageApi
import SdkApi

/// The email for `report`, from a server of `kind` (nil: the server's gone), reported at
/// `whenReported`.
func endingReportBody(_ report: StoredEndingReport, kind: ServerKind?, whenReported: String)
    -> String
{
    let reachedAt = hoursMinutesSeconds(report.positionMs)
    let length = report.runtimeMs.map(hoursMinutesSeconds) ?? "unknown"
    return [
        "\(report.title) ends wrong.",
        "",
        "Reported by: \(report.accountName)",
        "When: \(whenReported)",
        "Where it was: \(reachedAt) of \(length)",
        webLinkOf(kind, baseUrl: report.baseUrl, itemId: report.itemId)
            .map { link in "Open it: \(link)" },
        "Item id: \(report.itemId)",
    ]
    .compactMap { $0 }.joined(separator: "\n")
}

/// The title's page in the server's web app; nil when there's no right link to give. Plex's needs
/// the server's machine id, which isn't saved, so Plex gets none.
func webLinkOf(_ kind: ServerKind?, baseUrl: String, itemId: String) -> String? {
    switch kind {
        case .jellyfin:
            "\(String(baseUrl.reversed().drop { $0 == "/" }.reversed()))/web/#/details?id=\(itemId)"
        case .plex, nil: nil
    }
}

/// "1:02:03".
private func hoursMinutesSeconds(_ milliseconds: Int64) -> String {
    let seconds = milliseconds / 1000
    return "\(seconds / 3600):\(twoDigits(seconds / 60 % 60)):\(twoDigits(seconds % 60))"
}

private func twoDigits(_ number: Int64) -> String {
    number < 10 ? "0\(number)" : "\(number)"
}
