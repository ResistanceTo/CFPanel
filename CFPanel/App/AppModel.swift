import Foundation
import Observation
import OSLog

struct AppAlert: Identifiable, Equatable {
    let id = UUID()
    let title: LocalizedStringResource
    let message: String
}

/// App-shell state: the selected tab and the global alert. Cloudflare state belongs to `Workspace`
/// and the feature view models.
@Observable
final class AppModel {
    var selectedTab: AppTab = .dashboard
    var alert: AppAlert?

    @ObservationIgnored
    private let logger = Logger(subsystem: "org.zhaohe.CFPanel", category: "App")

    func presentNotice(_ message: String) {
        alert = AppAlert(title: "Done", message: message)
    }

    /// Reports a failure the user should know about. Cancelled work, including a dismissed Face ID
    /// prompt, is not a failure.
    func presentError(_ error: any Error) {
        guard error.isCancellation == false else { return }
        logFailure(error)
        alert = AppAlert(title: "Request Failed", message: error.localizedDescription)
    }

    /// Records a failed automatic load. Opening a screen the token cannot read must not interrupt.
    func logFailure(_ error: any Error) {
        guard error.isCancellation == false else { return }
        // Messages can quote resource names, so they stay private in the system log.
        logger.error("Request failed: \(error.localizedDescription, privacy: .private)")
    }
}

extension Error {
    /// Whether the work was cancelled by the app, the system, or the user.
    nonisolated var isCancellation: Bool {
        if self is CancellationError || self is DangerousActionCancelled {
            return true
        }
        let error = self as NSError
        return (error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled)
            || (error.domain == NSCocoaErrorDomain && error.code == NSUserCancelledError)
    }
}
