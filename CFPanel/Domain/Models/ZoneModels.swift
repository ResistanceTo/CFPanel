import Foundation

nonisolated struct CloudflareZone: Decodable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    let status: String

    var statusTitle: LocalizedStringResource {
        zoneStatusTitle(status)
    }
}

nonisolated enum CloudflareZoneType: String, Sendable {
    case full
    case partial
    case secondary
    case internalType = "internal"

    var title: LocalizedStringResource {
        switch self {
        case .full: "Full"
        case .partial: "Partial"
        case .secondary: "Secondary"
        case .internalType: "Internal"
        }
    }
}

nonisolated struct CloudflareZoneDetails: Decodable, Sendable {
    let status: String
    let type: CloudflareZoneType?
    let isPaused: Bool
    let nameServers: [String]
    let originalRegistrar: String?
    let accountName: String?

    enum CodingKeys: String, CodingKey {
        case status, type, paused, account
        case nameServers = "name_servers"
        case originalRegistrar = "original_registrar"
    }

    private enum AccountKeys: String, CodingKey {
        case name
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decode(String.self, forKey: .status)
        type = try container.decodeKnown(CloudflareZoneType.self, forKey: .type)
        isPaused = try container.decodeIfPresent(Bool.self, forKey: .paused) ?? false
        nameServers = try container.decodeIfPresent([String].self, forKey: .nameServers) ?? []
        originalRegistrar = try container.decodeIfPresent(String.self, forKey: .originalRegistrar)
        accountName = try? container
            .nestedContainer(keyedBy: AccountKeys.self, forKey: .account)
            .decodeIfPresent(String.self, forKey: .name)
    }

    var statusTitle: LocalizedStringResource {
        zoneStatusTitle(status)
    }
}

nonisolated private func zoneStatusTitle(_ status: String) -> LocalizedStringResource {
    switch status.lowercased() {
    case "active": "Active"
    case "pending": "Pending"
    case "initializing": "Initializing"
    case "moved": "Moved"
    default: "Unknown"
    }
}

nonisolated enum ZoneMode: String, Sendable {
    case standard
    case cdnOnly = "cdn_only"
    case dnsOnly = "dns_only"

    var title: LocalizedStringResource {
        switch self {
        case .standard: "Standard"
        case .cdnOnly: "CDN Only"
        case .dnsOnly: "DNS Only"
        }
    }
}

nonisolated struct ZoneDNSSettings: Decodable, Sendable {
    let flattenAllCNAMES: Bool
    let multiProvider: Bool
    let nsTTL: Int?
    let zoneMode: ZoneMode?

    enum CodingKeys: String, CodingKey {
        case flattenAllCNAMES = "flatten_all_cnames"
        case multiProvider = "multi_provider"
        case nsTTL = "ns_ttl"
        case zoneMode = "zone_mode"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        flattenAllCNAMES = try container.decodeIfPresent(Bool.self, forKey: .flattenAllCNAMES) ?? false
        multiProvider = try container.decodeIfPresent(Bool.self, forKey: .multiProvider) ?? false
        nsTTL = try container.decodeIfPresent(Int.self, forKey: .nsTTL)
        zoneMode = try container.decodeKnown(ZoneMode.self, forKey: .zoneMode)
    }
}
