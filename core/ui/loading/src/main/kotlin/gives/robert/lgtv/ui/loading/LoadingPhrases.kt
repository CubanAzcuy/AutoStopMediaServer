package gives.robert.lgtv.ui.loading

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject

/** A language the loading text comes in. */
enum class Language { English, Japanese }

/** The screens a loading screen can be heading to, for the departure board's 行先 (destination). */
enum class Destination { AddServer, SignInJellyfin, SignInPlex, SelectServer, SelectUser, Home, Movies, Shows, Details, Playback, Music, Search, Settings, Loading }

/**
 * The words loading screens show: playful "what's happening" lines and the names of screens,
 * in each [Language]. One place for them, so the boot log and the departure board say the same
 * things, and new languages go in one file.
 */
interface LoadingPhrases {
    /** All the loading lines in [language], in a stable order. */
    fun phrases(language: Language): List<String>

    /** The name of [destination] in [language], e.g. AddServer in Japanese is サーバーを追加する. */
    fun destination(destination: Destination, language: Language): String
}

/** The built-in English and Japanese text. */
@ContributesBinding(AppScope::class)
@Inject
class DefaultLoadingPhrases : LoadingPhrases {

    override fun phrases(language: Language): List<String> = PHRASES.map { it.of(language) }

    override fun destination(destination: Destination, language: Language): String =
        DESTINATIONS.getValue(destination).of(language)

    private class Text(val english: String, val japanese: String) {
        fun of(language: Language) = when (language) {
            Language.English -> english
            Language.Japanese -> japanese
        }
    }

    private companion object {
        val PHRASES = listOf(
            Text("Decoding data streams", "データストリームを解読中"),
            Text("Initializing optical interfaces", "光学インターフェースを起動中"),
            Text("Warming up the projector", "映写機を温めています"),
            Text("Recalibrating popcorn sensors", "ポップコーンセンサーを再調整中"),
            Text("Improving popcorn reception", "ポップコーンの受け取りを改善する"),
            Text("Buffering the multiverse", "マルチバースをバッファ中"),
            Text("Aligning subtitle matrices", "字幕マトリクスを調整中"),
            Text("Spooling film reels", "フィルムリールを巻いています"),
            Text("Dimming the house lights", "客席の照明を落としています"),
            Text("Indexing every character arc", "登場人物の成長を索引中"),
            Text("Rolling opening credits", "オープニングクレジット上映中"),
            Text("Calibrating surround sound", "サラウンドを調整中"),
            Text("Defragmenting plot twists", "どんでん返しを最適化中"),
            Text("Validating video encodings", "映像エンコードを検証中"),
            Text("Transmitting signals from orbit", "軌道上から信号を送信中"),
            Text("Rendering alternate endings", "もう一つの結末を描画中"),
            Text("Assembling the ensemble cast", "豪華キャストを集合中"),
            Text("Locating the remote", "リモコンを捜索中"),
        )

        val DESTINATIONS = mapOf(
            Destination.AddServer to Text("Add a server", "サーバーを追加する"),
            Destination.SignInJellyfin to Text("Jellyfin sign-in", "Jellyfinにサインイン"),
            Destination.SignInPlex to Text("Plex sign-in", "Plexにサインイン"),
            Destination.SelectServer to Text("Choose a server", "サーバーを選ぶ"),
            Destination.SelectUser to Text("Who's watching", "ユーザーを選ぶ"),
            Destination.Home to Text("Home", "ホーム"),
            Destination.Movies to Text("Movies", "映画"),
            Destination.Shows to Text("Shows", "テレビ番組"),
            Destination.Details to Text("Details", "作品情報"),
            Destination.Playback to Text("Playback", "再生"),
            Destination.Music to Text("Music", "音楽"),
            Destination.Search to Text("Search", "検索"),
            Destination.Settings to Text("Settings", "設定"),
            Destination.Loading to Text("Loading", "読み込み中"),
        )
    }
}
