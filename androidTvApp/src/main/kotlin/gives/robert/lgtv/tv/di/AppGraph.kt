package gives.robert.lgtv.tv.di

import android.app.Application
import androidx.work.WorkerFactory
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.DependencyGraph
import dev.zacsweers.metro.Provides
import gives.robert.lgtv.presenter.PresenterFactory
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.storage.api.DisplaySettingsStore
import okhttp3.OkHttpClient

/**
 * The app-wide Metro graph. Feature modules add to it with @ContributesIntoMap / @ContributesBinding
 * on AppScope; nothing here needs editing when a screen is added.
 */
@DependencyGraph(AppScope::class)
interface AppGraph {
    val presenterFactory: PresenterFactory

    /** The app's shared HTTP client (core/network): Glide loads pictures over it too. */
    val okHttp: OkHttpClient

    /** Every worker factory the modules contribute (WorkManager makes workers with them). */
    val workerFactories: Set<WorkerFactory>

    /** Who's signed in: starts and ends the signed-in user's session graph. */
    val signInManager: SignInManager

    /** How this TV draws things (the loading board's look), picked in Settings. */
    val displaySettings: DisplaySettingsStore

    @DependencyGraph.Factory
    fun interface Factory {
        fun create(@Provides application: Application): AppGraph
    }
}
