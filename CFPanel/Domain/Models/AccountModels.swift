import Foundation
import SwiftUI

nonisolated struct CloudflareAccount: Identifiable, Decodable, Hashable, Sendable {
    let id: String
    let name: String

    /// Account IDs are 32 hexadecimal characters.
    static func isValidID(_ value: String) -> Bool {
        value.count == 32 && value.allSatisfy { $0.isASCII && $0.isHexDigit }
    }
}

nonisolated enum AuthenticationMethod: String, Codable, Sendable {
    case accountToken
    case oauth
}

nonisolated struct TokenVerification: Decodable, Equatable, Sendable {
    nonisolated enum Status: String, Decodable, Sendable {
        case active
        case disabled
        case expired

        var title: LocalizedStringResource {
            switch self {
            case .active: "Active"
            case .disabled: "Disabled"
            case .expired: "Expired"
            }
        }

        var tint: Color {
            switch self {
            case .active: .green
            case .disabled: .orange
            case .expired: .red
            }
        }
    }

    let id: String
    let status: Status
    var expiresOn: Date?
    var notBefore: Date?

    enum CodingKeys: String, CodingKey {
        case id, status
        case expiresOn = "expires_on"
        case notBefore = "not_before"
    }

    /// OAuth access tokens have no verify endpoint. Cloudflare accepting requests is the verification.
    static let oauth = TokenVerification(id: "oauth", status: .active)
}
