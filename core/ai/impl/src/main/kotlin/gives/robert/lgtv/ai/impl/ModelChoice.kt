package gives.robert.lgtv.ai.impl

// Which model a box gets. The model file is the same on every CPU; what decides is whether the
// app runs as 64-bit (a 32-bit process can't map a 2.5 GB file) and how much memory the box has.

/** Total memory a box needs for [Gemma3FourB]: it uses about 3 GB, and Android needs the rest. */
const val FOUR_B_MIN_MEMORY_BYTES = 6L * 1024 * 1024 * 1024

/** [Gemma3FourB] for a 64-bit app on a box with at least [FOUR_B_MIN_MEMORY_BYTES]; else [Gemma3OneB]. */
fun modelFor(is64Bit: Boolean, totalMemoryBytes: Long): ModelSpec =
    if (is64Bit && totalMemoryBytes >= FOUR_B_MIN_MEMORY_BYTES) Gemma3FourB else Gemma3OneB
