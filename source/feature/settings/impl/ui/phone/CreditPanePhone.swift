import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The phone's list; a tap shows the entry's text in a sheet.
@Composable
func CreditPanePhone(_ credits: [Credit], hazeState: HazeState) {
    let opened = remember { mutableStateOf(Credit?.none) }
    LazyColumn(Modifier.empty.fillMaxSize(), verticalArrangement: .spacedBy(4)) { list in
        list.itemsIndexed(
            credits,
            key: { _, credit in credit.name },
            contentType: { _, _ in "credit" },
        ) { _, credit in
            CreditRow(
                credit,
                hazeState: hazeState,
                selected: false,
                modifier: .empty,
                onFocused: {},
                onClick: { opened.value = credit },
            )
        }
    }
    if let credit = opened.value {
        HourGlassSheet(onDismiss: { opened.value = nil }, spacing: 8) {
            CreditHeading(credit)
            for (index, paragraph) in paragraphs(of: credit.notice).enumerated() {
                key(index) { NoticeParagraph(paragraph) }
            }
        }
    }
}
