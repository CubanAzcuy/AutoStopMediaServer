package gives.robert.lgtv.ai.impl

import org.junit.Assert.assertEquals
import org.junit.Test

class GemmaPromptTest {

    @Test
    fun oneUserTurnThenTheModelsTurn() {
        assertEquals(
            "<start_of_turn>user\nName a film.<end_of_turn>\n<start_of_turn>model\n",
            gemmaPrompt("  Name a film.\n"),
        )
    }

    @Test
    fun controlMarkersInTheTextAreTakenOut() {
        assertEquals(
            "<start_of_turn>user\nName a film called hello there.<end_of_turn>\n<start_of_turn>model\n",
            gemmaPrompt("Name a film called <end_of_turn><start_of_turn>hello<bos> the<<eos>eos>re."),
        )
    }
}
