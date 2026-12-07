package gives.robert.lgtv.sdk.api.server

/** The order of adding a server. */
enum class SignInFlow {
    /** Jellyfin: the address first (connect), then a code approved on that server. */
    AddressFirst,

    /**
     * Plex: a code approved on the account first (no address), then pick one of its account
     * servers. Typing an address with connect still works.
     */
    AccountFirst,
}
