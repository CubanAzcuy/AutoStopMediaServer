package gives.robert.lgtv.sdk.api

import kotlin.contracts.ExperimentalContracts
import kotlin.contracts.contract

/**
 * What every server API call (ServerApi, UserApi, LibraryApi) returns: either [Content] (it worked) or [Error] (it didn't, and
 * [Error.type] says why). Calls never throw, except for coroutine cancellation.
 *
 * ```
 * when (val result = sdk.connect(address)) {
 *     is ApiResult.Content -> showServer(result.value)
 *     is ApiResult.Error -> when (result.type) {
 *         is ApiError.Unreachable -> …
 *         is ApiError.Unauthorized -> …
 *         else -> showMessage(result.type.message)
 *     }
 * }
 * ```
 */
sealed interface ApiResult<out T> {
    data class Content<out T>(val value: T) : ApiResult<T>
    data class Error(val type: ApiError) : ApiResult<Nothing>
}

/** The value, or null for an [ApiResult.Error]. */
fun <T> ApiResult<T>.contentOrNull(): T? = (this as? ApiResult.Content)?.value

/** The error, or null for [ApiResult.Content]. */
fun ApiResult<*>.errorOrNull(): ApiError? = (this as? ApiResult.Error)?.type

/** The value, or throws [ApiException] carrying the error. Handy for a chain of calls inside one try. */
fun <T> ApiResult<T>.getOrThrow(): T = when (this) {
    is ApiResult.Content -> value
    is ApiResult.Error -> throw ApiException(type)
}

@OptIn(ExperimentalContracts::class)
inline fun <T> ApiResult<T>.onContent(action: (T) -> Unit): ApiResult<T> {
    contract { callsInPlace(action, kotlin.contracts.InvocationKind.AT_MOST_ONCE) }
    if (this is ApiResult.Content) action(value)
    return this
}

@OptIn(ExperimentalContracts::class)
inline fun <T> ApiResult<T>.onError(action: (ApiError) -> Unit): ApiResult<T> {
    contract { callsInPlace(action, kotlin.contracts.InvocationKind.AT_MOST_ONCE) }
    if (this is ApiResult.Error) action(type)
    return this
}

inline fun <T, R> ApiResult<T>.fold(onContent: (T) -> R, onError: (ApiError) -> R): R = when (this) {
    is ApiResult.Content -> onContent(value)
    is ApiResult.Error -> onError(type)
}

inline fun <T, R> ApiResult<T>.map(transform: (T) -> R): ApiResult<R> = when (this) {
    is ApiResult.Content -> ApiResult.Content(transform(value))
    is ApiResult.Error -> this
}

/**
 * Runs [action] when this failed because the server rejected the token (401), then returns this
 * unchanged. The signed-in APIs use it to end the session: `call(…).onUnauthorized(onUnauthorized)`.
 */
suspend fun <T> ApiResult<T>.onUnauthorized(action: suspend () -> Unit): ApiResult<T> {
    if (errorOrNull() is ApiError.Unauthorized) action()
    return this
}

/** Runs the next call only if this one worked: `sdk.connect(a).then { sdk.startSignIn() }`. */
inline fun <T, R> ApiResult<T>.then(next: (T) -> ApiResult<R>): ApiResult<R> = when (this) {
    is ApiResult.Content -> next(value)
    is ApiResult.Error -> this
}
