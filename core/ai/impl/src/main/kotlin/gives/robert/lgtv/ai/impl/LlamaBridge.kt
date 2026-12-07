package gives.robert.lgtv.ai.impl

/**
 * The native side (gemma_bridge.cpp, built with llama.cpp). Not thread-safe: [GemmaModel] calls
 * it from one coroutine at a time. A model is a handle (a native pointer); 0 means it didn't load.
 */
internal object LlamaBridge {
    init {
        System.loadLibrary("gemma_bridge")
    }

    /**
     * Loads the .gguf at [path] with room for [contextSize] tokens, reading prompts [batchSize]
     * tokens at a time, on [threads] threads; 0 if it couldn't.
     */
    external fun nativeLoad(path: String, contextSize: Int, batchSize: Int, threads: Int): Long

    /** The model's answer to [prompt] (already in the model's chat format), as UTF-8. */
    external fun nativeGenerate(handle: Long, prompt: String, maxTokens: Int, temperature: Float): ByteArray

    external fun nativeFree(handle: Long)
}
