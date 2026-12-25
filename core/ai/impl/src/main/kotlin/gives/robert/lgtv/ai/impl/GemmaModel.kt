package gives.robert.lgtv.ai.impl

import android.app.ActivityManager
import android.app.Application
import android.content.ComponentCallbacks2
import android.content.res.Configuration
import android.os.Process
import android.util.Log
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesIntoSet
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import dev.zacsweers.metro.binding
import gives.robert.lgtv.ai.api.LanguageModel
import gives.robert.lgtv.ai.api.ModelStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import java.io.File
import java.util.concurrent.Executors
import kotlin.time.Duration.Companion.minutes
import kotlin.time.measureTimedValue
import kotlin.time.measureTime

/**
 * [LanguageModel] on the box itself, free and offline: Gemma 3 in llama.cpp: 4B on a 64-bit box with plenty of memory, else 1B (see
 * [modelFor]). The file lives in the app's own storage.
 */
@ContributesIntoSet(AppScope::class, binding = binding<RankedLanguageModel>())
@SingleIn(AppScope::class)
@Inject
class GemmaModel(application: Application, okHttp: OkHttpClient) : RankedLanguageModel {

    companion object {
        private const val TAG = "GemmaModel"

        /** Tokens per answer, prompt included: short questions and answers keep memory low. */
        private const val CONTEXT_TOKENS = 1024

        /** At most four threads: TV chips have four big cores at best. */
        private const val MAX_THREADS = 4

        /**
         * Cores left for everything else (the screen, the player): one. The model's threads also
         * run a step below normal priority, so the screen gets the CPU first.
         */
        private const val CORES_LEFT_FREE = 1

        /** Tokens read per step while reading the prompt: small, so its memory peak stays low. */
        private const val BATCH_TOKENS = 128

        /** A loaded model is freed after this long without a question: it takes a lot of memory. */
        private val IDLE_UNLOAD = 2.minutes
    }

    /** The model this box uses (see [modelFor]). */
    val model: ModelSpec = modelFor(
        is64Bit = Process.is64Bit(),
        totalMemoryBytes = ActivityManager.MemoryInfo().also { memory ->
            application.getSystemService(ActivityManager::class.java).getMemoryInfo(memory)
        }.totalMem,
    )
    private val spec = model
    /** After the cloud: slower and knows less, but works offline once downloaded. */
    override val priority: Int = 10
    override val canAnswer: Boolean get() = !nativeMissing && downloader.downloaded(spec) != null
    override val displayName: String = model.displayName
    override val downloadBytes: Long = model.sizeBytes
    private val downloader = ModelDownloader(
        directory = File(application.filesDir, "models"),
        trust = ClockTolerantTrustManager(TrustedClock(application)),
        okHttp = okHttp,
    )

    /** One native call at a time: loading, answering and freeing all go through it. */
    private val lock = Mutex()

    /**
     * The model's own thread, a step below normal priority; llama.cpp's worker threads start from
     * it and inherit that, so the screen gets the CPU first. Not "background" priority: Android
     * can squeeze background threads onto fewer cores, and the answer took 50 s that way.
     */
    private val modelThread = Executors.newSingleThreadExecutor { task ->
        Thread({
            Process.setThreadPriority(Process.THREAD_PRIORITY_LESS_FAVORABLE)
            task.run()
        }, "gemma")
    }.asCoroutineDispatcher()

    /** The loaded model's native handle; 0 when not loaded. */
    private var handle = 0L

    private val _status = MutableStateFlow<ModelStatus>(
        if (downloader.downloaded(spec) != null) ModelStatus.Downloaded else ModelStatus.NotDownloaded,
    )
    override val status: StateFlow<ModelStatus> = _status.asStateFlow()

    /** Downloads outlive screens: they belong to the model, which lives as long as the app. */
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var downloading: Job? = null

    /** Frees the model [IDLE_UNLOAD] after the last answer. Guarded by [lock]. */
    private var idleUnload: Job? = null

    /** The native library wouldn't load: there's no model on this box. */
    @Volatile
    private var nativeMissing = false

    /** Frees the model too when the system runs short of memory (or the app leaves the screen). */
    private val memoryCallbacks = object : ComponentCallbacks2 {
        override fun onTrimMemory(level: Int) {
            @Suppress("DEPRECATION")
            if (level >= ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW) scope.launch { unload() }
        }

        override fun onConfigurationChanged(newConfig: Configuration) = Unit

        @Deprecated("Deprecated in Java")
        override fun onLowMemory() {
            scope.launch { unload() }
        }
    }

    init {
        application.registerComponentCallbacks(memoryCallbacks)
    }

    override fun startDownload() {
        if (downloader.downloaded(spec) != null || downloading?.isActive == true) return
        downloading = scope.launch { download() }
    }

    private suspend fun download() {
        _status.value = ModelStatus.Downloading(0f)
        _status.value = try {
            val shortOfSpace = downloader.shortOfSpace(spec)
            if (shortOfSpace != null) {
                ModelStatus.Failed(shortOfSpace)
            } else {
                // Only whole percents: every chunk would be thousands of updates (and redraws) per download.
                var shownPercent = 0
                downloader.download(spec) { fraction ->
                    val percent = (fraction * 100).toInt()
                    if (percent != shownPercent) {
                        shownPercent = percent
                        _status.value = ModelStatus.Downloading(percent / 100f)
                    }
                }
                Log.i(TAG, "downloaded ${spec.fileName}")
                ModelStatus.Downloaded
            }
        } catch (exception: Exception) {
            Log.w(TAG, "download failed", exception)
            ModelStatus.Failed("download failed: ${exception.message}")
        }
    }

    override suspend fun answer(instruction: String, maxTokens: Int, temperature: Float): String? = lock.withLock {
        idleUnload?.cancel()
        try {
            withContext(modelThread) {
                val loaded = loadIfNeeded() ?: return@withContext null
                val (answer, took) = measureTimedValue {
                    val prompt = gemmaPrompt(instruction).toByteArray(Charsets.UTF_8)
                    LlamaBridge.nativeGenerate(loaded, prompt, maxTokens, temperature).decodeToString().trim()
                }
                // The length only: the answer says what was asked about.
                Log.i(TAG, "answered ${answer.length} characters in $took")
                // Nothing (a prompt too long, a failure) is no answer.
                answer.ifEmpty { null }
            }
        } finally {
            idleUnload = scope.launch {
                delay(IDLE_UNLOAD)
                unload()
            }
        }
    }

    override suspend fun unload() = lock.withLock {
        withContext(modelThread) {
            if (handle != 0L) LlamaBridge.nativeFree(handle)
            handle = 0L
            if (_status.value == ModelStatus.Ready) _status.value = ModelStatus.Downloaded
        }
    }

    /** The loaded model's handle, loading it first if needed; null if it isn't downloaded or won't load. */
    private fun loadIfNeeded(): Long? {
        if (handle != 0L) return handle
        val file = downloader.downloaded(spec) ?: return null
        val threads = (Runtime.getRuntime().availableProcessors() - CORES_LEFT_FREE).coerceIn(1, MAX_THREADS)
        val took = try {
            measureTime { handle = LlamaBridge.nativeLoad(file.absolutePath, CONTEXT_TOKENS, BATCH_TOKENS, threads) }
        } catch (missing: LinkageError) {
            Log.e(TAG, "the native library didn't load", missing)
            nativeMissing = true
            _status.value = ModelStatus.Failed("the model can't run on this box")
            return null
        }
        Log.i(TAG, "loaded ${spec.displayName} in $took (handle ${handle != 0L})")
        _status.value = if (handle != 0L) ModelStatus.Ready else ModelStatus.Failed("the model wouldn't load")
        return handle.takeIf { it != 0L }
    }
}
