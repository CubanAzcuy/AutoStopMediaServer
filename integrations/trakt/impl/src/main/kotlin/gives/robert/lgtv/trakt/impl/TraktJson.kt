package gives.robert.lgtv.trakt.impl

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// Trakt's JSON (snake_case). Nulls are left out when sent (the app's ApiJson): an app without a
// client secret (new Trakt apps get none) sends only its client id.

@Serializable
internal data class DeviceCodeRequest(@SerialName("client_id") val clientId: String)

@Serializable
internal data class DeviceTokenRequest(
    val code: String,
    @SerialName("client_id") val clientId: String,
    @SerialName("client_secret") val clientSecret: String? = null,
)

@Serializable
internal data class RefreshRequest(
    @SerialName("refresh_token") val refreshToken: String,
    @SerialName("client_id") val clientId: String,
    @SerialName("client_secret") val clientSecret: String? = null,
    @SerialName("grant_type") val grantType: String = "refresh_token",
)

@Serializable
internal data class DeviceCodeResponse(
    @SerialName("device_code") val deviceCode: String,
    @SerialName("user_code") val userCode: String,
    @SerialName("verification_url") val verificationUrl: String,
    @SerialName("expires_in") val expiresIn: Int,
    val interval: Int,
)

@Serializable
internal data class TokenResponse(
    @SerialName("access_token") val accessToken: String,
    @SerialName("refresh_token") val refreshToken: String,
    @SerialName("expires_in") val expiresIn: Long,
)

@Serializable
internal data class SettingsResponse(val user: SettingsUser)

@Serializable
internal data class SettingsUser(val username: String)

@Serializable
internal data class IdsJson(val tmdb: Int? = null, val imdb: String? = null, val tvdb: Int? = null)

@Serializable
internal data class RefJson(val ids: IdsJson)

@Serializable
internal data class EpisodeNumberJson(val season: Int, val number: Int)

@Serializable
internal data class ScrobbleBody(
    val movie: RefJson? = null,
    val show: RefJson? = null,
    val episode: EpisodeNumberJson? = null,
    val progress: Double,
)

@Serializable
internal data class EpisodeRefJson(val number: Int)

@Serializable
internal data class SeasonRefJson(val number: Int, val episodes: List<EpisodeRefJson>)

@Serializable
internal data class ShowRefJson(val ids: IdsJson, val seasons: List<SeasonRefJson>)

@Serializable
internal data class HistoryBody(
    val movies: List<RefJson> = emptyList(),
    val shows: List<ShowRefJson> = emptyList(),
)

@Serializable
internal data class WatchedMovieJson(val movie: RefJson)

@Serializable
internal data class WatchedShowJson(val show: RefJson, val seasons: List<SeasonRefJson> = emptyList())
