import CoreNavigation
import CorePresenter
import CoreUILogic
import DataEmailApi
import DataLibraryApi
import FeatureMainApi
import FeaturePlayerApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// What the player is opened with: the key, and what makes its video engines (the screen's, which
/// knows the platform).
public struct PlayerLaunch: Sendable {
    public var key: TitlePlayer
    public var engines: any VideoEngineFactory

    public init(key: TitlePlayer, engines: any VideoEngineFactory) {
        self.key = key
        self.engines = engines
    }
}

/// How long things wait; tests shorten them.
public struct PlayerTimings: Sendable {
    /// Black, with the controls up, this long after the end before leaving.
    public var afterEnd: Duration
    /// The controls hide this long after the last key, while playing.
    public var controlsFor: Duration
    public var noticeFor: Duration
    /// How often a playing video's position goes to the server.
    public var reportEvery: Duration
    /// How often to check whether a new stream is ready, before its first report.
    public var readyPoll: Duration

    public init(
        afterEnd: Duration = .seconds(3),
        controlsFor: Duration = .seconds(5),
        noticeFor: Duration = .seconds(5),
        reportEvery: Duration = .seconds(10),
        readyPoll: Duration = .milliseconds(500),
    ) {
        self.afterEnd = afterEnd
        self.controlsFor = controlsFor
        self.noticeFor = noticeFor
        self.reportEvery = reportEvery
        self.readyPoll = readyPoll
    }
}
