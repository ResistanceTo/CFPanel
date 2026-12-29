import Foundation

/// Something worth pointing out about a Pages project or Worker, derived from what Cloudflare returned.
nonisolated struct OperationalNote: Identifiable, Equatable, Sendable {
    nonisolated enum Severity: String, Sendable {
        case critical
        case warning
        case info
    }

    let severity: Severity
    let title: String
    let message: String

    var id: String { "\(severity.rawValue)-\(title)" }
}
