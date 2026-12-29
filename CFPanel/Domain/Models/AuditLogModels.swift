import SwiftUI

nonisolated enum AuditLogTimeRange: String, CaseIterable, Identifiable, Sendable {
    case last24Hours
    case last7Days
    case last30Days

    var id: String { rawValue }

    var title: String {
        switch self {
        case .last24Hours: "24H"
        case .last7Days: "7D"
        case .last30Days: "30D"
        }
    }

    func start(before end: Date) -> Date {
        let days = switch self {
        case .last24Hours: 1
        case .last7Days: 7
        case .last30Days: 30
        }
        return end.addingTimeInterval(TimeInterval(-days * 86_400))
    }
}

nonisolated enum AuditLogScope: String, CaseIterable, Identifiable, Sendable {
    case currentZone
    case account

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .currentZone: "Current Zone"
        case .account: "Account"
        }
    }
}

/// An entry of Cloudflare's Audit Logs v2.
nonisolated struct AuditLogEntry: Identifiable, Hashable, Decodable, Sendable {
    nonisolated struct Action: Hashable, Decodable, Sendable {
        let type: String?
        let result: String?
        let description: String?
        let time: Date?
    }

    nonisolated struct Actor: Hashable, Decodable, Sendable {
        let id: String?
        let email: String?
        let ipAddress: String?
        let tokenName: String?
        let context: String?

        enum CodingKeys: String, CodingKey {
            case id, email, context
            case ipAddress = "ip_address"
            case tokenName = "token_name"
        }
    }

    nonisolated struct Resource: Hashable, Decodable, Sendable {
        let id: String?
        let type: String?
        let product: String?
    }

    nonisolated struct Zone: Hashable, Decodable, Sendable {
        let id: String?
        let name: String?
    }

    let id: String
    let action: Action?
    let actor: Actor?
    let resource: Resource?
    let zone: Zone?
    /// The HTTP request behind the entry.
    let raw: JSONValue?

    var actionTitle: String {
        action?.description?.nonEmpty ?? action?.type?.nonEmpty?.humanized ?? "Unknown Action"
    }

    var resultTitle: String {
        action?.result?.nonEmpty?.humanized ?? "Unknown"
    }

    var resultTint: Color {
        switch action?.result?.lowercased() {
        case "success": .green
        case "failure", "failed", "error": .red
        default: .orange
        }
    }

    var actorTitle: String {
        actor?.email?.nonEmpty
            ?? actor?.tokenName?.nonEmpty
            ?? actor?.ipAddress?.nonEmpty
            ?? actor?.id?.nonEmpty?.middleEllipsizedToken
            ?? "Unknown Actor"
    }

    var resourceTitle: String {
        let parts = [resource?.product, resource?.type].compactMap { $0?.nonEmpty?.humanized }
        return parts.joined(separator: " · ").nonEmpty
            ?? zone?.name?.nonEmpty
            ?? resource?.id?.nonEmpty?.middleEllipsizedToken
            ?? "Resource Unavailable"
    }

    var interfaceTitle: String? {
        actor?.context?.nonEmpty?.humanized
    }
}
