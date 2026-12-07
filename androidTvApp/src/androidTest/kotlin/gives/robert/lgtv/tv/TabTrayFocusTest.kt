package gives.robert.lgtv.tv

import androidx.compose.ui.input.key.Key
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.pressKey
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Going down to the buttons and back up must return to the tab that was selected, not a neighbour. */
@RunWith(AndroidJUnit4::class)
class TabTrayFocusTest {

    @get:Rule
    val rule = createAndroidComposeRule<MainActivity>()

    @Test
    fun returningFromButtonsKeepsSelectedTab() {
        // Focus starts on the first tab. Two steps right selects Test 3.
        repeat(2) {
            rule.onRoot().performKeyInput { pressKey(Key.DirectionRight) }
            rule.waitForIdle()
        }
        rule.onNodeWithTag("Test 3").assertIsSelected()

        // Down to the buttons, across to the other button, then back up into the tray.
        rule.onRoot().performKeyInput { pressKey(Key.DirectionDown) }
        rule.waitForIdle()
        rule.onRoot().performKeyInput { pressKey(Key.DirectionRight) }
        rule.waitForIdle()
        rule.onRoot().performKeyInput { pressKey(Key.DirectionUp) }
        rule.waitForIdle()

        rule.onNodeWithTag("Test 3").assertIsSelected()
        rule.onNodeWithTag("Test 1").assertIsNotSelected()
        rule.onNodeWithTag("Test 2").assertIsNotSelected()
        rule.onNodeWithTag("Test 4").assertIsNotSelected()
    }

    /** Selecting the last tab, then going down to a button and back, must keep the last tab. */
    @Test
    fun returningFromButtonsKeepsLastTab() {
        repeat(4) {
            rule.onRoot().performKeyInput { pressKey(Key.DirectionRight) }
            rule.waitForIdle()
        }
        rule.onNodeWithTag("Test 5").assertIsSelected()

        rule.onRoot().performKeyInput { pressKey(Key.DirectionDown) }
        rule.waitForIdle()
        rule.onRoot().performKeyInput { pressKey(Key.DirectionUp) }
        rule.waitForIdle()

        rule.onNodeWithTag("Test 5").assertIsSelected()
        rule.onNodeWithTag("Test 2").assertIsNotSelected()
    }
}
