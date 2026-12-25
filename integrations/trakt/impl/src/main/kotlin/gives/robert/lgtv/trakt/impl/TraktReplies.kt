package gives.robert.lgtv.trakt.impl

/** More pages than this is a mistake, not a watch history. */
private const val MAX_PAGES = 200

/** How many pages a list has, from its page count header; one when it has none. */
internal fun pageCountOf(header: String?): Int = header?.toIntOrNull()?.coerceIn(1, MAX_PAGES) ?: 1

/** Whether a refused token refresh says the grant itself is no good (not the app's id, not a passing fault). */
internal fun isRevokedGrant(status: Int, body: String): Boolean = (status == 400 || status == 401) && "invalid_grant" in body
