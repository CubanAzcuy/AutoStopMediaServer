import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The field and the room around it.
private let fieldRoom: CGFloat = 80
/// The Back button and the space after it.
private let backRoom: CGFloat = 52

/// Presentational only: the grid look's search. The field at the top (open), then what matches as the same posters as Home, or a line saying why
/// there are none. Focus stays in the field while results come in; Down reaches them. The phone style has a bar with a way back.
@Composable
public func GridSearchScreen(screen: Screen<GridSearchState, GridSearchEvent>) {
    let hazeState = LocalHazeState.current
    let state = screen.state
    let phone = LocalLayoutStyle.current == .phone
    let side = screenSidePadding()
    // On a Mac the field and Back stand on the line of the window's buttons.
    let line = phone ? nil : windowButtonsLine()
    let top = phone ? glassTopBarHeight() : line != nil ? 0 : max(32 + WindowInsets.statusBars.asPaddingValues().top, windowButtonsInset().top)
    let bottom = WindowInsets.navigationBars.asPaddingValues().bottom + 48
    // Room beside the field for the TV style's Back button.
    let backShown = line == nil && showsBackButton(layout: LocalLayoutStyle.current, input: LocalInputStyle.current)
    // The phone's page starts under the platform's bar, where it has one: this takes it back up, so the title stands once.
    Box(underPlatformTopBar().fillMaxSize()) {
        Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1).windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))) {
            Column(Modifier.empty.fillMaxSize().padding(top: top), spacing: 16) {
                Box(Modifier.empty.fillMaxWidth().padding(horizontal: side).then(line.map { Modifier.empty.height($0) } ?? .empty),
                    contentAlignment: .center) {
                    if line == nil {
                        GlassBackButton(hazeState: hazeState, onClick: { screen.eventSink(.backClicked) },
                                        modifier: Modifier.empty.align(.centerStart))
                    }
                    HourGlassSearchField(hazeState: hazeState, query: state.query,
                                         onQueryChange: { screen.eventSink(.queryChanged($0)) },
                                         modifier: Modifier.empty.padding(horizontal: backShown ? backRoom : 0),
                                         onSubmit: { screen.eventSink(.queryChanged($0)) }, startExpanded: true,
                                         expandedWidth: phone ? nil : searchDefaultWidth, showsMic: false)
                }
                if let message = state.message {
                    Box(Modifier.empty.fillMaxWidth().padding(start: side, top: 48, end: side), contentAlignment: .topCenter) {
                        BasicText(message, style: LocalAppTypography.current.titleMedium.copy(color: onBackgroundColor()))
                    }
                } else if let results = state.results {
                    PosterGrid(results, onClick: { screen.eventSink(.play($0.id)) },
                               contentPadding: EdgeInsets(left: side, top: 8, right: side, bottom: bottom), focusFirst: false)
                }
            }
        }
        if phone {
            GlassTopBar("Search", hazeState: hazeState, modifier: Modifier.empty.align(.topCenter), start: {
                HourGlassButton("Back", hazeState: hazeState, onClick: { screen.eventSink(.backClicked) })
            })
        } else if line != nil {
            CornerBackButton(hazeState: hazeState, onClick: { screen.eventSink(.backClicked) })
        }
    }
    if let notice = state.notice {
        NoticeSheet(title: "Can't play this now", message: notice, onOk: { screen.eventSink(.noticeClosed) })
    }
    TimeUpPopup(state.timeUp, onOk: { screen.eventSink(.timeUpOk) })
}
