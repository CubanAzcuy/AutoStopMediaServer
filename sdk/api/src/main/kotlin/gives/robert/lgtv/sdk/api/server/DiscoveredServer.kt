package gives.robert.lgtv.sdk.api.server

/** A server found on the local network. [address] is its base URL. */
data class DiscoveredServer(val id: String, val name: String, val address: String)
