package gives.robert.lgtv.ai.impl

/**
 * A model file to download and run: where it comes from, its [sizeBytes] and [sha256] (the
 * download is checked against both before it's used), and its [fileName] on the box.
 * [displayName] is how settings name it ("Gemma 3 1B").
 */
data class ModelSpec(
    val displayName: String,
    val fileName: String,
    val url: String,
    val sizeBytes: Long,
    val sha256: String,
)

/**
 * Gemma 3 1B Instruct, 4-bit (Q4_0), about 722 MB: small enough for a 32-bit TV box, and it knows
 * its films. Q4_0, not the K-quants: llama.cpp repacks Q4_0 for ARM's NEON when it loads, much
 * faster on old TV cores (the SHIELD's Cortex-A57 has no dot-product instructions). bartowski's
 * build on Hugging Face (no sign-in needed).
 */
val Gemma3OneB = ModelSpec(
    displayName = "Gemma 3 1B",
    fileName = "google_gemma-3-1b-it-Q4_0.gguf",
    url = "https://huggingface.co/bartowski/google_gemma-3-1b-it-GGUF/resolve/main/google_gemma-3-1b-it-Q4_0.gguf",
    sizeBytes = 721_918_720,
    sha256 = "4c62ce8950bc6d5ba5124a70fc13ece971fabd4dc5705477f305a6c3eb6294cd",
)

/**
 * Gemma 3 4B Instruct, 4-bit (Q4_0, see [Gemma3OneB]), about 2.4 GB: better at obscure films, but
 * needs about 3 GB of memory while answering, so only for 64-bit boxes with plenty of RAM (see [modelFor]).
 */
val Gemma3FourB = ModelSpec(
    displayName = "Gemma 3 4B",
    fileName = "google_gemma-3-4b-it-Q4_0.gguf",
    url = "https://huggingface.co/bartowski/google_gemma-3-4b-it-GGUF/resolve/main/google_gemma-3-4b-it-Q4_0.gguf",
    sizeBytes = 2_369_929_632,
    sha256 = "824eac1a66f41074afa1e4dc8834216505c32175878b44a929c50c1baf05720e",
)
