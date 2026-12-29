import Foundation

nonisolated struct EmailRoutingSettings: Decodable, Sendable {
    let enabled: Bool
    let status: String?
}

/// Cloudflare documents every field as optional, so a missing one stays blank instead of failing the list.
nonisolated struct EmailDNSRecord: Decodable, Hashable, Sendable, Identifiable {
    let type: String
    let name: String
    let content: String
    let ttl: Int?
    let priority: Int?

    enum CodingKeys: String, CodingKey {
        case type, name, content, ttl, priority
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decodeIfPresent(String.self, forKey: .type) ?? ""
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        content = try container.decodeIfPresent(String.self, forKey: .content) ?? ""
        ttl = try? container.decode(Int.self, forKey: .ttl)
        priority = try? container.decode(Int.self, forKey: .priority)
    }

    var id: String { "\(type):\(name):\(content)" }

    var ttlText: String {
        ttl.map(TTLSelection.title(for:)) ?? "Auto"
    }
}

/// Cloudflare returns the required records as a list, or as an object that also carries
/// configuration errors while the zone is not set up correctly.
nonisolated struct EmailRoutingDNSStatus: Decodable, Sendable {
    nonisolated struct Issue: Decodable, Hashable, Sendable {
        let code: String?
        let missing: EmailDNSRecord?

        var message: String {
            if let missing {
                return "\(missing.type) record is missing: \(missing.name) → \(missing.content)"
            }
            return code?.nonEmpty?.humanized ?? "Email Routing DNS validation failed."
        }
    }

    let records: [EmailDNSRecord]
    let issues: [Issue]

    enum CodingKeys: String, CodingKey {
        case records = "record"
        case issues = "errors"
    }

    init(records: [EmailDNSRecord] = [], issues: [Issue] = []) {
        self.records = records
        self.issues = issues
    }

    init(from decoder: Decoder) throws {
        if let records = try? [EmailDNSRecord](from: decoder) {
            self.init(records: records)
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            records: try container.decodeIfPresent([EmailDNSRecord].self, forKey: .records) ?? [],
            issues: try container.decodeIfPresent([Issue].self, forKey: .issues) ?? []
        )
    }
}

nonisolated struct EmailRoutingRule: Decodable, Hashable, Sendable, Identifiable {
    nonisolated struct Action: Decodable, Hashable, Sendable {
        let type: String
        let value: [String]?
    }

    nonisolated struct Matcher: Decodable, Hashable, Sendable {
        let type: String
        let field: String?
        let value: String?

        var summary: String {
            type == "all" ? "All unmatched mail" : "\(field ?? "value"): \(value ?? "configured")"
        }
    }

    let id: String
    let name: String?
    let enabled: Bool?
    let priority: Int?
    let actions: [Action]
    let matchers: [Matcher]

    var title: String {
        name?.nonEmpty ?? matcherSummary
    }

    var isEnabled: Bool {
        enabled ?? true
    }

    var forwardAddresses: [String] {
        actions.filter { $0.type == "forward" }.flatMap { $0.value ?? [] }
    }

    var actionSummary: String {
        forwardAddresses.joined(separator: ", ").nonEmpty
            ?? actions.first?.type.humanized
            ?? "No actions configured"
    }

    var matcherSummary: String {
        matchers.map(\.summary).joined(separator: "  ·  ").nonEmpty ?? "No matcher configured"
    }
}

nonisolated struct EmailDestinationAddress: Decodable, Hashable, Sendable, Identifiable {
    let id: String
    let email: String
    let verified: Date?

    var isVerified: Bool { verified != nil }
}

nonisolated struct EmailSendingSubdomain: Decodable, Hashable, Sendable, Identifiable {
    let id: String
    let name: String

    enum CodingKeys: String, CodingKey {
        case id = "tag"
        case name
    }
}
