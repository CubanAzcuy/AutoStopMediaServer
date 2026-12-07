package gives.robert.lgtv.testing

import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner

/** Who tests are signed in as: a Jellyfin server called Den. */
val TestSession: AccountSession = PrimaryAccountOwner(ServerKind.JELLYFIN, "Den", Session("http://den", "token", user = null))
