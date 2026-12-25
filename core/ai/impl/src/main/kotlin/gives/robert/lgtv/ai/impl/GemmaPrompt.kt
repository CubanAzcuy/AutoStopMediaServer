package gives.robert.lgtv.ai.impl

// Gemma's chat format: each turn between <start_of_turn> and <end_of_turn>, then an open model
// turn for it to answer in. Gemma has no system turn: instructions go at the top of the user's.

/** Gemma's control tokens, as text. */
private val CONTROL_MARKERS = Regex("<(start_of_turn|end_of_turn|bos|eos)>")

/** [instruction] as one user turn, ready for the model to answer. */
fun gemmaPrompt(instruction: String): String =
    "<start_of_turn>user\n${withoutControlMarkers(instruction).trim()}<end_of_turn>\n<start_of_turn>model\n"

/**
 * [text] without control markers: it holds what people said and titles, and the prompt is read with
 * special tokens on. Again until none is left, so taking one out can't make another.
 */
private fun withoutControlMarkers(text: String): String {
    var cleaned = text
    while (CONTROL_MARKERS.containsMatchIn(cleaned)) cleaned = cleaned.replace(CONTROL_MARKERS, "")
    return cleaned
}
