import Foundation

/// The Cloudflare scopes behind one CFPanel feature, and whether the user wants to grant them.
nonisolated struct OAuthFeaturePermission: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let description: String
    let readScopes: [String]
    var editScopes: [String] = []
    /// CFPanel cannot work without this permission.
    var isRequired = false

    var isEnabled = true
    var canEdit = false

    var hasEditOption: Bool { editScopes.isEmpty == false }
}

nonisolated enum OAuthPermissionPreset: CaseIterable, Sendable {
    case readOnly
    case readWrite

    var title: String {
        switch self {
        case .readOnly: "Read Only"
        case .readWrite: "Read / Write"
        }
    }
}

/// The permissions the user chose to grant before signing in.
nonisolated struct OAuthPermissionSelection: Equatable, Sendable {
    private(set) var permissions = OAuthScopeCatalog.permissions

    var scopes: Set<String> {
        permissions.filter(\.isEnabled).reduce(into: []) { scopes, permission in
            scopes.formUnion(permission.readScopes)
            if permission.canEdit {
                scopes.formUnion(permission.editScopes)
            }
        }
    }

    /// Nil when the user picked individual permissions that match no preset.
    var preset: OAuthPermissionPreset? {
        OAuthPermissionPreset.allCases.first { preset in
            var candidate = self
            candidate.apply(preset)
            return candidate == self
        }
    }

    mutating func apply(_ preset: OAuthPermissionPreset) {
        for index in permissions.indices {
            permissions[index].isEnabled = true
            permissions[index].canEdit = preset == .readWrite && permissions[index].hasEditOption
        }
    }

    mutating func toggleRead(_ permissionID: String) {
        update(permissionID) { permission in
            guard permission.isRequired == false else { return }
            permission.isEnabled.toggle()
            permission.canEdit = permission.canEdit && permission.isEnabled
        }
    }

    mutating func toggleEdit(_ permissionID: String) {
        update(permissionID) { permission in
            guard permission.isEnabled, permission.hasEditOption else { return }
            permission.canEdit.toggle()
        }
    }

    private mutating func update(_ permissionID: String, _ change: (inout OAuthFeaturePermission) -> Void) {
        guard let index = permissions.firstIndex(where: { $0.id == permissionID }) else { return }
        change(&permissions[index])
    }
}

nonisolated enum OAuthScopeCatalog {
    static let permissions: [OAuthFeaturePermission] = [
        .init(
            id: "account",
            title: "Account Context",
            description: "Load account-level context and account-owned product surfaces inside CFPanel.",
            readScopes: ["account-settings.read"]
        ),
        .init(
            id: "zones",
            title: "Zones",
            description: "Load sites, zone status, and site-level details.",
            readScopes: ["zone.read"],
            isRequired: true
        ),
        .init(
            id: "dns",
            title: "DNS",
            description: "Inspect and edit DNS records when needed.",
            readScopes: ["dns.read"],
            editScopes: ["dns.write"]
        ),
        .init(
            id: "analytics",
            title: "Analytics",
            description: "Show traffic charts, usage metrics, and account-level analytics.",
            readScopes: ["analytics.read", "account-analytics.read"]
        ),
        .init(
            id: "zone_settings",
            title: "Site Settings",
            description: "Load SSL/TLS, security, caching, and edge feature settings.",
            readScopes: ["zone-settings.read"],
            editScopes: ["zone-settings.write", "cache.purge"]
        ),
        .init(
            id: "waf",
            title: "WAF",
            description: "Inspect or update zone WAF controls.",
            readScopes: ["zone-waf.read"],
            editScopes: ["zone-waf.write"]
        ),
        .init(
            id: "rules",
            title: "Rulesets",
            description: "Review and update zone rulesets, redirects, origin rules, and transform rules.",
            readScopes: ["config-settings.read", "origin.read", "dynamic-redirect.read", "transform-rules.read"],
            editScopes: ["config-settings.write", "origin.write", "dynamic-redirect.write", "transform-rules.write"]
        ),
        .init(
            id: "pages",
            title: "Pages",
            description: "Inspect Pages projects and deployment metadata exposed to OAuth clients.",
            readScopes: ["page.read"],
            editScopes: ["page.write"]
        ),
        .init(
            id: "workers_scripts",
            title: "Workers Scripts",
            description: "Load Workers scripts, deployments, versions, and runtime configuration.",
            readScopes: ["workers-scripts.read"],
            editScopes: ["workers-scripts.write"]
        ),
        .init(
            id: "workers_routes",
            title: "Workers Routes",
            description: "Inspect and manage route bindings and exposed Worker domains.",
            readScopes: ["workers-routes.read"],
            editScopes: ["workers-routes.write"]
        ),
        .init(
            id: "r2",
            title: "R2",
            description: "Browse R2 buckets and object storage metadata.",
            readScopes: ["workers-r2.read"],
            editScopes: ["workers-r2.write"]
        ),
        .init(
            id: "d1",
            title: "D1",
            description: "Inspect D1 databases and metadata.",
            readScopes: ["d1.read"],
            editScopes: ["d1.write"]
        ),
        .init(
            id: "kv",
            title: "KV",
            description: "Browse and edit Workers KV namespaces and keys.",
            readScopes: ["workers-kv-storage.read"],
            editScopes: ["workers-kv-storage.write"]
        ),
        .init(
            id: "queues",
            title: "Queues",
            description: "Inspect queue catalogs, producer/consumer counts, and queue details.",
            readScopes: ["queues.read"],
            editScopes: ["queues.write"]
        ),
        .init(
            id: "vectorize",
            title: "Vectorize",
            description: "Inspect Vectorize indexes and metadata indexes tied to the selected account.",
            readScopes: ["vectorize.read"],
            editScopes: ["vectorize.write"]
        ),
        .init(
            id: "mail_routing",
            title: "Email Routing",
            description: "Inspect routing rules, destination addresses, and inbound email configuration.",
            readScopes: ["email-routing-rule.read", "email-routing-address.read"],
            editScopes: ["email-routing-rule.write", "email-routing-address.write"]
        ),
        .init(
            id: "mail_sending",
            title: "Email Sending",
            description: "Inspect sending domains and email sending configuration exposed by Cloudflare.",
            readScopes: ["email-sending.read"],
            editScopes: ["email-sending.write"]
        ),
        .init(
            id: "audit",
            title: "Audit Logs",
            description: "Review account activity and security-related audit trails surfaced by Cloudflare.",
            readScopes: ["account-logs.read", "access-audit-log.read"]
        )
    ]
}
