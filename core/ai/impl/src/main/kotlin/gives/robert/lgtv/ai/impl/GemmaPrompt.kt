package gives.robert.lgtv.ai.impl

// Gemma's chat format: each turn between <start_of_turn> and <end_of_turn>, then an open model
// turn for it to answer in. Gemma has no system turn: instructions go at the top of the user's.

/** [instruction] as one user turn, ready for the model to answer. */
fun gemmaPrompt(instruction: String): String =
    "<start_of_turn>user\n${instruction.trim()}<end_of_turn>\n<start_of_turn>model\n"
