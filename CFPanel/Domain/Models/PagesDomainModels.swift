import Foundation

nonisolated struct PagesProjectDomain: Identifiable, Decodable, Sendable {
    let id: String
    let name: String
    let status: String?
    let validationData: Validation?
    let verificationData: Verification?

    enum CodingKeys: String, CodingKey {
        case id, name, status
        case validationData = "validation_data"
        case verificationData = "verification_data"
    }

    nonisolated struct Validation: Decodable, Sendable {
        let method: String?
        let status: String?
        let errorMessage: String?
        let txtName: String?
        let txtValue: String?

        enum CodingKeys: String, CodingKey {
            case method, status
            case errorMessage = "error_message"
            case txtName = "txt_name"
            case txtValue = "txt_value"
        }

        var summary: String {
            [method?.nonEmpty?.uppercased(), status?.nonEmpty?.humanized]
                .compactMap(\.self)
                .joined(separator: " · ")
                .nonEmpty ?? "Validation unavailable"
        }

        var txtRecord: String? {
            guard let name = txtName?.nonEmpty, let value = txtValue?.nonEmpty else { return nil }
            return "\(name) = \(value)"
        }
    }

    nonisolated struct Verification: Decodable, Sendable {
        let status: String?
        let errorMessage: String?

        enum CodingKeys: String, CodingKey {
            case status
            case errorMessage = "error_message"
        }

        var summary: String {
            status?.nonEmpty?.humanized ?? "Verification unavailable"
        }
    }

    nonisolated enum Health: Sendable {
        case active
        case pending
        case attention
        case unknown
    }

    var health: Health {
        let hasError = [
            (validationData?.status, validationData?.errorMessage),
            (verificationData?.status, verificationData?.errorMessage)
        ]
        .contains { status, message in
            message?.isEmpty == false || ["error", "failed"].contains(status?.lowercased() ?? "")
        }

        switch status?.trimmed.lowercased() {
        case "active":
            return .active
        case "initializing", "pending", "pending_deletion", "pending_validation", "moved":
            return hasError ? .attention : .pending
        case "deactivated", "blocked", "error":
            return .attention
        default:
            return hasError ? .attention : .unknown
        }
    }

    var statusTitle: String {
        status?.trimmed.nonEmpty?.humanized ?? "Unknown"
    }
}
