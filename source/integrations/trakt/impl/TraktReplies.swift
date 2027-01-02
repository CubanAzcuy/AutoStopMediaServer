/// More pages than this is a mistake, not a watch history.
private let maxPages = 200

/// How many pages a list has, from its page count header; one when it has none.
func pageCountOf(_ header: String?) -> Int {
    header.flatMap { Int($0) }.map { min(max($0, 1), maxPages) } ?? 1
}

/// Whether a refused token refresh says the grant itself is no good (not the app's id, not a
/// passing fault).
func isRevokedGrant(status: Int, body: String) -> Bool {
    (status == 400 || status == 401) && body.contains("invalid_grant")
}
