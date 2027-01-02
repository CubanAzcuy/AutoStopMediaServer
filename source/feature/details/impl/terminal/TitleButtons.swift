import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The buttons of the page that the terminal has keys for, with what each would do now.
@Composable
func TitleButtons(_ actions: DetailsActions, opensEpisodes: Bool, otherPicture: String) {
    Column {
        if opensEpisodes { Text("enter  Episodes") }
        for button in actions.buttons {
            key(button.action) {
                switch button.action {
                    case .play:
                        Text((opensEpisodes ? "^P     " : "enter  ") + button.label)
                        Text("^T     \(otherPicture)")
                    case .watched: Text("^W     \(button.label)" + (button.on ? " ✓" : ""))
                    case .favorite: Text("^F     \(button.label)" + (button.on ? " ★" : ""))
                    case .restart: Text("^B     \(button.label)")
                    case .trailer, .mediaInfo: Box()
                }
            }
        }
    }
    if let notice = actions.notice { Text(notice, color: .yellow) }
}
