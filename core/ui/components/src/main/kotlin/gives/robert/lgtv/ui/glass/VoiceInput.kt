package gives.robert.lgtv.ui.glass

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.util.Log
import androidx.activity.compose.LocalActivityResultRegistryOwner
import androidx.activity.compose.ManagedActivityResultLauncher
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.ActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat

/**
 * Voice input that listens inside the app, with no system voice dialog on top.
 *
 * ```
 * val voice = rememberVoiceInput(
 *     onPartial = { query = it },             // live: grows word by word while the user speaks
 *     onResult = { query = it; search(it) },  // final text once they stop
 * )
 * MicButton(onClick = { if (voice.isListening) voice.stop() else voice.start() })
 * ```
 *
 * Flow: [start] asks for the microphone permission the first time, then listens with
 * [SpeechRecognizer]. Words arrive through `onPartial` as they're recognised, the final text
 * through `onResult`, and `onFinished` runs when listening ends for any reason.
 *
 * Devices with no recognition service fall back to the system voice dialog. Previews and
 * screenshot tests get a no-op.
 */
@Stable
class VoiceInput internal constructor(
    private val context: Context?,
    private val onStart: (VoiceInput) -> Unit,
) {
    /** True from [start] until the recogniser returns, fails or is stopped. Drives the red glow. */
    var isListening: Boolean by mutableStateOf(false)
        internal set

    internal var onPartial: (String) -> Unit = {}
    internal var onResult: (String) -> Unit = {}
    internal var onFinished: () -> Unit = {}
    private var recognizer: SpeechRecognizer? = null

    /** The recogniser's callbacks: partial text, the result, and the end (any reason). */
    private val listener = object : RecognitionListener {
        override fun onPartialResults(partialResults: Bundle?) {
            partialResults.bestMatch()?.let(onPartial)
        }

        override fun onResults(results: Bundle?) {
            results.bestMatch()?.let(onResult)
            finish()
        }

        override fun onError(error: Int) {
            // No match and timeouts are normal ends ("didn't hear anything"), not failures to report.
            Log.d("VoiceInput", "Recogniser ended with error $error")
            finish()
        }

        override fun onReadyForSpeech(params: Bundle?) = Unit
        override fun onBeginningOfSpeech() = Unit
        override fun onRmsChanged(rmsdB: Float) = Unit
        override fun onBufferReceived(buffer: ByteArray?) = Unit
        override fun onEndOfSpeech() = Unit
        override fun onEvent(eventType: Int, params: Bundle?) = Unit
    }

    /** Starts listening, asking for the microphone first if needed. Does nothing if already listening. */
    fun start() {
        if (!isListening) onStart(this)
    }

    /** Stops listening early. Whatever was heard so far still arrives as the result. */
    fun stop() {
        recognizer?.stopListening()
    }

    /** Stops listening and drops what was heard. */
    fun cancel() {
        recognizer?.cancel()
        finish()
    }

    internal fun listen() {
        val appContext = context ?: return finish()
        val speech = recognizer ?: SpeechRecognizer.createSpeechRecognizer(appContext).also { made ->
            made.setRecognitionListener(listener)
            recognizer = made
        }
        isListening = true
        speech.startListening(
            Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                .putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, appContext.packageName),
        )
    }

    internal fun finish() {
        if (isListening) {
            isListening = false
            onFinished()
        }
    }

    internal fun destroy() {
        recognizer?.destroy()
        recognizer = null
        isListening = false
    }
}

private fun Bundle?.bestMatch(): String? =
    this?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.takeIf { it.isNotBlank() }

/** See [VoiceInput]. */
@Composable
fun rememberVoiceInput(
    onPartial: (String) -> Unit = {},
    onResult: (String) -> Unit,
    onFinished: () -> Unit = {},
): VoiceInput {
    // Previews and screenshot tests have no activity: voice is a no-op there.
    if (LocalActivityResultRegistryOwner.current == null) {
        return remember { VoiceInput(context = null, onStart = { it.finish() }) }
    }
    val context = LocalContext.current
    val available = remember(context) { SpeechRecognizer.isRecognitionAvailable(context) }

    // Lazily filled holder, so the launchers below can call back into the VoiceInput they belong to.
    val holder = remember { arrayOfNulls<VoiceInput>(1) }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        val voice = holder[0] ?: return@rememberLauncherForActivityResult
        if (granted) voice.listen() else voice.finish()
    }
    val systemDialog = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        val voice = holder[0] ?: return@rememberLauncherForActivityResult
        result.spokenText()?.let(voice.onResult)
        voice.finish()
    }

    val voice = remember(context, available) {
        VoiceInput(context) { voice ->
            when {
                !available -> voice.launchSystemDialog(systemDialog)
                ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
                    PackageManager.PERMISSION_GRANTED -> voice.listen()
                else -> {
                    voice.isListening = true
                    permission.launch(Manifest.permission.RECORD_AUDIO)
                }
            }
        }.also { holder[0] = it }
    }
    // Always call the latest lambdas, even after recomposition. Set once composition succeeds (not
    // during it), so an abandoned composition pass can't leave stale callbacks behind.
    SideEffect {
        voice.onPartial = onPartial
        voice.onResult = onResult
        voice.onFinished = onFinished
    }
    DisposableEffect(voice) { onDispose { voice.destroy() } }
    return voice
}

/** Fallback for devices without a recognition service: the system voice dialog. */
private fun VoiceInput.launchSystemDialog(launcher: ManagedActivityResultLauncher<Intent, ActivityResult>) {
    isListening = true
    try {
        launcher.launch(
            Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM),
        )
    } catch (missing: ActivityNotFoundException) {
        Log.w("VoiceInput", "No speech recogniser on this device", missing)
        finish()
    }
}

private fun ActivityResult.spokenText(): String? =
    data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
