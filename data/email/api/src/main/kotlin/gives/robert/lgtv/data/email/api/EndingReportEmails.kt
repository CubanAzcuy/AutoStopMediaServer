package gives.robert.lgtv.data.email.api

/**
 * Emails the "bad ending" reports saved on this TV (EndingReports saves them) to the owner. One
 * that can't be sent stays saved and goes next time.
 */
interface EndingReportEmails {
    /**
     * Emails every saved report not sent yet, oldest first; stops at the first that fails. Runs in
     * the background, in the app's scope: it carries on after the screen that asked closes.
     */
    fun sendUnsent()
}
