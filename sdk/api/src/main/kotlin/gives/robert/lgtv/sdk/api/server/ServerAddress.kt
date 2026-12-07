package gives.robert.lgtv.sdk.api.server

/**
 * A typed server address made usable: trims spaces and trailing slashes, and adds `http://` when
 * there's no scheme (people type `192.168.1.20:8096`). Home servers are usually plain http.
 */
fun normalizeServerAddress(address: String): String {
    val trimmed = address.trim().trimEnd('/')
    return if ("://" in trimmed) trimmed else "http://$trimmed"
}
