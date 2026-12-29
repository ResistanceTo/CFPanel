import Foundation

nonisolated enum CloudflareRulesetPhase: String, CaseIterable, Identifiable, Hashable, Sendable {
    case dynamicRedirect = "http_request_dynamic_redirect"
    case configSettings = "http_config_settings"
    case origin = "http_request_origin"
    case firewallCustom = "http_request_firewall_custom"
    case rateLimit = "http_ratelimit"
    case cacheSettings = "http_request_cache_settings"
    case firewallManaged = "http_request_firewall_managed"

    /// Phases that block, challenge, or throttle traffic.
    static let protection: [CloudflareRulesetPhase] = [.firewallCustom, .firewallManaged, .rateLimit]
    /// Phases that steer requests or change caching.
    static let delivery: [CloudflareRulesetPhase] = [.dynamicRedirect, .configSettings, .origin, .cacheSettings]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dynamicRedirect:
            "Single Redirects"
        case .configSettings:
            "Configuration Rules"
        case .origin:
            "Origin Rules"
        case .firewallCustom:
            "Custom WAF Rules"
        case .rateLimit:
            "Rate Limiting"
        case .cacheSettings:
            "Cache Rules"
        case .firewallManaged:
            "Managed WAF"
        }
    }

    var subtitle: String {
        switch self {
        case .dynamicRedirect:
            "Review zone-level redirect logic executed before request handling continues."
        case .configSettings:
            "Inspect per-request config changes such as security level and feature toggles."
        case .origin:
            "See origin steering, host header, and resolve overrides applied at the edge."
        case .firewallCustom:
            "Audit custom WAF expressions that allow, block, skip, or challenge traffic."
        case .rateLimit:
            "Review rules that throttle abusive traffic before it reaches the origin."
        case .cacheSettings:
            "Inspect cache eligibility, TTL, and cache-key behavior configured by rule."
        case .firewallManaged:
            "See managed WAF deployments and overrides attached to the zone entry point."
        }
    }

    var systemImage: String {
        switch self {
        case .dynamicRedirect:
            "arrow.trianglehead.branch"
        case .configSettings:
            "switch.2"
        case .origin:
            "point.3.connected.trianglepath.dotted"
        case .firewallCustom:
            "shield.lefthalf.filled"
        case .rateLimit:
            "speedometer"
        case .cacheSettings:
            "externaldrive.badge.checkmark"
        case .firewallManaged:
            "lock.shield"
        }
    }
}

/// A rule with every field Cloudflare returned, so an update can send back the ones the app ignores.
nonisolated struct CloudflareRule: Identifiable, Hashable, Decodable, Sendable {
    let id: String
    let action: String
    let isEnabled: Bool
    let lastUpdated: Date?
    let rawValue: JSONValue

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        id = try container.decode(String.self, forKey: "id")
        action = try container.decode(String.self, forKey: "action")
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: "enabled") ?? true
        lastUpdated = try container.decodeIfPresent(Date.self, forKey: "last_updated")
        rawValue = try JSONValue(from: decoder)
    }

    var version: String? { rawValue["version"]?.stringValue?.nonEmpty }
    var ref: String? { rawValue["ref"]?.stringValue?.nonEmpty }
    var description: String? { rawValue["description"]?.stringValue?.nonEmpty }
    var expression: String? { rawValue["expression"]?.stringValue?.nonEmpty }
    var actionParameters: JSONValue? { rawValue["action_parameters"].flatMap { $0 == .null ? nil : $0 } }

    var displayTitle: String {
        description ?? ref ?? actionTitle
    }

    var actionTitle: String {
        action.humanized
    }

    var categoriesTitle: String? {
        guard case .array(let categories)? = rawValue["categories"] else { return nil }
        return categories.compactMap(\.stringValue).joined(separator: " · ").nonEmpty
    }

    var actionParametersSummary: String? {
        guard let actionParameters else { return nil }
        if let rulesetID = actionParameters["id"]?.stringValue {
            return "Target ruleset \(rulesetID.middleEllipsizedToken)"
        }
        return actionParameters.inlineSummary?.nonEmpty ?? "No parameters"
    }

    /// The managed or custom ruleset this rule runs, for `execute` rules.
    var executedRulesetID: String? {
        action == "execute" ? actionParameters?["id"]?.stringValue?.nonEmpty : nil
    }

    /// The body that turns the rule on or off and keeps everything else as it is.
    func updatePayload(enabled: Bool) -> JSONValue {
        let readOnlyKeys: Set<String> = ["id", "version", "last_updated", "categories"]
        var payload = (rawValue.objectValue ?? [:]).filter { readOnlyKeys.contains($0.key) == false }
        payload["enabled"] = .bool(enabled)
        return .object(payload)
    }
}

nonisolated struct CloudflareRuleset: Identifiable, Hashable, Decodable, Sendable {
    let id: String
    let name: String
    let description: String?
    let kind: String?
    let version: String?
    let lastUpdated: Date?
    private(set) var rules: [CloudflareRule]
    let rawValue: JSONValue

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        id = try container.decode(String.self, forKey: "id")
        name = try container.decodeIfPresent(String.self, forKey: "name") ?? ""
        description = try container.decodeIfPresent(String.self, forKey: "description")
        kind = try container.decodeIfPresent(String.self, forKey: "kind")
        version = try container.decodeIfPresent(String.self, forKey: "version")
        lastUpdated = try container.decodeIfPresent(Date.self, forKey: "last_updated")
        // Cloudflare omits `rules` when the ruleset is empty.
        rules = try container.decodeIfPresent([CloudflareRule].self, forKey: "rules") ?? []
        rawValue = try JSONValue(from: decoder)
    }

    var enabledRuleCount: Int {
        rules.count(where: \.isEnabled)
    }

    func removingRule(id: String) -> CloudflareRuleset {
        var copy = self
        copy.rules.removeAll { $0.id == id }
        return copy
    }
}

nonisolated enum RulesPhaseState: Equatable, Sendable {
    case notLoaded
    /// Nil when the phase has no entry point ruleset.
    case loaded(CloudflareRuleset?)
    case failed(String)

    var ruleset: CloudflareRuleset? {
        guard case .loaded(let ruleset) = self else { return nil }
        return ruleset
    }

    var errorMessage: String? {
        guard case .failed(let message) = self else { return nil }
        return message
    }
}
