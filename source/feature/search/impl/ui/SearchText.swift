import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// What stands where the results will be before anything's been asked: every form's.
let searchHint = "Type a title"
let searchHintWithModel = "Type a title, or describe a movie or show and ask the AI"

/// A line of the search's quieter text, on the background.
@Composable
func SecondaryText(_ text: String, modifier: Modifier = .empty) {
    OnBackgroundText(
        text,
        ink: rememberOnBackgroundColor(),
        style: LocalAppTypography.current.bodyLarge,
        modifier: modifier,
        alpha: 0.8,
    )
}
