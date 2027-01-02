import CoreBasics
import CoreStorageApi
import DataEmailApi
import SafeDI
import SdkApi

/// `EndingReportEmails` through the `EmailSender` (to the owner's own address). One that isn't
/// configured sends nothing: the reports stay saved.
@Instantiable(fulfillingAdditionalTypes: [EndingReportEmails.self])
public final class DefaultEndingReportEmails: EndingReportEmails, Instantiable {
    @Received private let endingReportStore: any EndingReportStore
    /// What kind of server a report is from, for its link.
    @Received private let serverStore: any ServerStore
    @Received private let emailSender: any EmailSender
    private let now: @Sendable () -> Int64
    private let locale: Locale
    private let timeZone: TimeZone
    /// The send asked for last. The next one starts after it: one at a time, so a report isn't sent
    /// twice.
    private let lastSending = Locked<Task<Void, Never>?>(nil)

    public init(
        endingReportStore: any EndingReportStore,
        serverStore: any ServerStore,
        emailSender: any EmailSender,
        now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) },
        locale: Locale = .current,
        timeZone: TimeZone = .current,
    ) {
        self.endingReportStore = endingReportStore
        self.serverStore = serverStore
        self.emailSender = emailSender
        self.now = now
        self.locale = locale
        self.timeZone = timeZone
    }

    public func sendUnsent() {
        lastSending.withLock { last in
            let before = last
            last = Task {
                await before?.value
                await self.sendAll()
            }
        }
    }

    /// Returns when everything asked for so far has been tried.
    func finished() async {
        let sending = lastSending.withLock { $0 }
        await sending?.value
    }

    private func sendAll() async {
        guard emailSender.configured else { return }
        do {
            for report in try await endingReportStore.unsent() {
                let body = try await bodyOf(report)
                try await emailSender.send(subject: "Bad ending: \(report.title)", body: body)
                try await endingReportStore.markSent(id: report.id, atMillis: now())
            }
        } catch {
            // It stays saved and goes next time. Nothing is logged: what a mail server answers can
            // hold the address.
        }
    }

    private func bodyOf(_ report: StoredEndingReport) async throws -> String {
        let whenReported = dayAndTimeText(
            millis: report.reportedAtMillis,
            locale: locale,
            timeZone: timeZone,
        )
        return endingReportBody(
            report,
            kind: try await serverStore.server(baseUrl: report.baseUrl)?.kind,
            whenReported: whenReported,
        )
    }
}
