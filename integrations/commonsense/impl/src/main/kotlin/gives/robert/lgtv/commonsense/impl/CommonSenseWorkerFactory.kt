package gives.robert.lgtv.commonsense.impl

import android.content.Context
import androidx.work.ListenableWorker
import androidx.work.WorkerFactory
import androidx.work.WorkerParameters
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesIntoSet
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.ai.api.LanguageModel
import gives.robert.lgtv.commonsense.api.CommonSenseApi
import gives.robert.lgtv.storage.api.CatalogStore

/** Makes [CommonSenseWorker]s with what they need from the app graph (the app's WorkManager uses every contributed factory). */
@ContributesIntoSet(AppScope::class, binding = binding<WorkerFactory>())
@Inject
class CommonSenseWorkerFactory(
    private val catalog: CatalogStore,
    private val commonSense: CommonSenseApi,
    private val model: LanguageModel,
) : WorkerFactory() {
    override fun createWorker(appContext: Context, workerClassName: String, workerParameters: WorkerParameters): ListenableWorker? =
        if (workerClassName == CommonSenseWorker::class.java.name) CommonSenseWorker(appContext, workerParameters, catalog, commonSense, model)
        else null
}
