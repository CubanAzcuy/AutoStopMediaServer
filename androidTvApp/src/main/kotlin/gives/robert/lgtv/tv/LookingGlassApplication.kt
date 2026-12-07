package gives.robert.lgtv.tv

import android.app.Application
import androidx.work.Configuration
import androidx.work.DelegatingWorkerFactory
import com.bumptech.glide.Glide
import com.bumptech.glide.integration.okhttp3.OkHttpUrlLoader
import com.bumptech.glide.load.model.GlideUrl
import dev.zacsweers.metro.createGraphFactory
import gives.robert.lgtv.tv.di.AppGraph
import java.io.InputStream

/** Builds the Metro graph once for the whole process. */
class LookingGlassApplication : Application(), Configuration.Provider {
    val graph: AppGraph by lazy { createGraphFactory<AppGraph.Factory>().create(this) }

    /** WorkManager makes its workers with the modules' factories (they inject from the graph). */
    override val workManagerConfiguration: Configuration
        get() = Configuration.Builder()
            .setWorkerFactory(DelegatingWorkerFactory().apply { graph.workerFactories.forEach(::addFactory) })
            .build()

    override fun onCreate() {
        super.onCreate()
        // Pictures load over the app's shared OkHttp client too (one connection pool for everything).
        Glide.get(this).registry.replace(GlideUrl::class.java, InputStream::class.java, OkHttpUrlLoader.Factory(graph.okHttp))
    }
}
