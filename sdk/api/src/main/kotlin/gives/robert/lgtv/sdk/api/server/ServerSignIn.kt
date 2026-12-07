package gives.robert.lgtv.sdk.api.server

/** A server reached with an account, and the session to use on it. */
data class ServerSignIn(val server: ServerInfo, val session: Session)
