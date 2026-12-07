package gives.robert.lgtv.data.account.impl

import gives.robert.lgtv.data.account.api.SubAccount
import gives.robert.lgtv.sdk.session.SubAccountLook
import gives.robert.lgtv.storage.api.StoredSubAccount

/** A saved sub account as the app sees it (its PIN stays in storage). */
internal fun StoredSubAccount.toSubAccount() = SubAccount(id = id, name = name, maxAge = maxAge, look = lookOf(look), timed = timed)

/** How a look is saved. */
internal fun SubAccountLook.code(): String = name.lowercase()

/** A saved look; anything unknown is simple (the safer). */
internal fun lookOf(code: String): SubAccountLook = SubAccountLook.entries.firstOrNull { it.code() == code } ?: SubAccountLook.SIMPLE
