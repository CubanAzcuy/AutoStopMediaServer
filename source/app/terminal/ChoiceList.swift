import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// One row to choose: what it says, and a quieter word after it.
struct Choice: Hashable {
    var id: String
    var label: String
    var detail: String?
    var color: Color?

    init(id: String, label: String, detail: String? = nil, color: Color? = nil) {
        self.id = id
        self.label = label
        self.detail = detail
        self.color = color
    }
}

/// A short list to choose from with the arrows; Enter picks, Space ticks. It takes the keys while nothing else has the focus.
@Composable
func ChoiceList(_ choices: [Choice], modifier: Modifier = Modifier(), state: ListState? = nil, onMoved: @escaping (Int) -> Void = { _ in },
                onToggled: ((Int) -> Void)? = nil, onPicked: @escaping (Int) -> Void) {
    let own = rememberListState()
    let list = state ?? own
    let count = choices.count
    let keys: (KeyEvent) -> Bool = { event in
        guard count > 0 else { return false }
        let before = list.selected
        if list.handle(event.key, count: count) {
            if list.selected != before { onMoved(list.selected) }
            return true
        }
        let selected = min(list.selected, count - 1)
        switch event.key {
        case .enter:
            onPicked(selected)
            return true
        case .character(" "):
            guard let onToggled else { return false }
            onToggled(selected)
            return true
        default: return false
        }
    }
    SelectableList(choices, id: \.id, state: list, modifier: modifier.fillMaxWidth().onKeyEvent(keys)) { choice, isSelected in
        Row(spacing: 2) {
            Text(choice.label, color: choice.color, style: isSelected ? .bold : [], maxLines: 1)
            if let detail = choice.detail { Text(detail, style: .dim, maxLines: 1) }
        }
    }
}
