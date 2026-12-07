package gives.robert.lgtv.sdk.api.server

/** A server that answered: its name, version and the [baseUrl] that reached it. */
data class ServerInfo(val name: String, val version: String?, val baseUrl: String)
