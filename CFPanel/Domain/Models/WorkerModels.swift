import Foundation

nonisolated struct WorkerScript: Identifiable, Decodable, Sendable {
    let id: String
    let createdOn: Date?
    let modifiedOn: Date?
    let hasAssets: Bool?
    let hasModules: Bool?
    let usageModel: String?

    enum CodingKeys: String, CodingKey {
        case id
        case createdOn = "created_on"
        case modifiedOn = "modified_on"
        case hasAssets = "has_assets"
        case hasModules = "has_modules"
        case usageModel = "usage_model"
    }
}

/// A script as the catalog shows it. workers.dev, custom domains, and cron triggers need one request
/// per script, so they are loaded on the detail pages and not claimed to be absent here.
nonisolated struct WorkerSummary: Identifiable, Sendable {
    let script: WorkerScript
    /// Routes in the selected zone. Nil when they could not be loaded.
    let routeCount: Int?

    var id: String { script.id }

    var lastModified: Date? {
        script.modifiedOn ?? script.createdOn
    }

    var hasRoutes: Bool {
        (routeCount ?? 0) > 0
    }

    var routeSummary: String {
        switch routeCount {
        case nil: "Endpoint status unavailable"
        case 1?: "1 route"
        case let count?: "\(count) routes"
        }
    }
}

// MARK: - Bindings

nonisolated struct WorkerBinding: Identifiable, Hashable, Decodable, Sendable {
    let name: String
    let type: String
    private let rawValue: JSONValue

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        name = try container.decodeIfPresent(String.self, forKey: "name") ?? "Unnamed Binding"
        type = try container.decodeIfPresent(String.self, forKey: "type") ?? "unknown"
        rawValue = try JSONValue(from: decoder)
    }

    var id: String { "\(type):\(name)" }

    var typeTitle: String {
        type.replacingOccurrences(of: "_", with: " ").localizedUppercase
    }

    /// The resource behind the binding. Values of `plain_text` and similar bindings are never shown.
    var summary: String? {
        let resourceKeys = [
            "namespace_id",
            "bucket_name",
            "queue_name",
            "database_name",
            "dataset",
            "service",
            "environment",
            "class_name",
            "index_name",
            "project_id",
            "id"
        ]
        return resourceKeys.lazy.compactMap { rawValue[$0]?.stringValue?.nonEmpty }.first
            ?? rawValue.objectValue?.keys.filter { $0 != "name" && $0 != "type" }.sorted().joined(separator: ", ").nonEmpty
    }
}

// MARK: - Releases

nonisolated struct WorkerDeploymentList: Decodable, Sendable {
    let deployments: [WorkerDeployment]
}

/// Annotations that Wrangler and the dashboard attach to a deployment or version.
nonisolated struct WorkerAnnotations: Decodable, Sendable {
    let message: String?
    let triggeredBy: String?

    enum CodingKeys: String, CodingKey {
        case message = "workers/message"
        case triggeredBy = "workers/triggered_by"
    }
}

nonisolated struct WorkerDeployment: Identifiable, Decodable, Sendable {
    nonisolated struct Version: Identifiable, Decodable, Sendable {
        let id: String
        /// Share of traffic, from 0 to 100.
        let percentage: Double

        enum CodingKeys: String, CodingKey {
            case id = "version_id"
            case percentage
        }

        var trafficShare: String {
            (percentage / 100).formatted(.percent.precision(.fractionLength(0 ... 2)))
        }
    }

    let id: String
    let createdOn: Date?
    let source: String?
    let strategy: String?
    let versions: [Version]
    let annotations: WorkerAnnotations?
    let authorEmail: String?

    enum CodingKeys: String, CodingKey {
        case id, source, strategy, versions, annotations
        case createdOn = "created_on"
        case authorEmail = "author_email"
    }
}

nonisolated struct WorkerVersionPage: Decodable, Sendable {
    let items: [WorkerVersion]?
}

nonisolated struct WorkerVersion: Identifiable, Decodable, Sendable {
    nonisolated struct Metadata: Decodable, Sendable {
        let authorEmail: String?
        let createdOn: Date?
        let modifiedOn: Date?
        let source: String?

        enum CodingKeys: String, CodingKey {
            case source
            case authorEmail = "author_email"
            case createdOn = "created_on"
            case modifiedOn = "modified_on"
        }
    }

    let id: String
    let number: Int?
    let metadata: Metadata?
    let annotations: WorkerAnnotations?

    var title: String {
        number.map { "v\($0)" } ?? "Unnumbered"
    }
}

nonisolated struct WorkerVersionDetail: Decodable, Sendable {
    nonisolated struct Resources: Decodable, Sendable {
        let bindings: [WorkerBinding]?
        let runtime: Runtime?

        enum CodingKeys: String, CodingKey {
            case bindings
            case runtime = "script_runtime"
        }
    }

    nonisolated struct Runtime: Decodable, Sendable {
        let usageModel: String?
        let compatibilityDate: String?
        let compatibilityFlags: [String]?
        let limits: JSONValue?

        enum CodingKeys: String, CodingKey {
            case limits
            case usageModel = "usage_model"
            case compatibilityDate = "compatibility_date"
            case compatibilityFlags = "compatibility_flags"
        }
    }

    let startupTimeMilliseconds: Int?
    let resources: Resources?

    enum CodingKeys: String, CodingKey {
        case resources
        case startupTimeMilliseconds = "startup_time_ms"
    }
}

nonisolated struct WorkerReleaseSnapshot: Sendable {
    let deployments: [WorkerDeployment]
    let versions: [WorkerVersion]
    let operationalNotes: [OperationalNote]

    init(
        deployments: Result<[WorkerDeployment], any Error>,
        versions: Result<[WorkerVersion], any Error>
    ) {
        self.deployments = (deployments.value ?? []).sorted(byNewest: \.createdOn)
        self.versions = (versions.value ?? []).sorted { ($0.number ?? -1) > ($1.number ?? -1) }

        var notes: [OperationalNote] = []
        if let message = deployments.errorMessage {
            notes.append(OperationalNote(
                severity: .warning,
                title: "Deployment history unavailable",
                message: message
            ))
        } else if self.deployments.isEmpty {
            notes.append(OperationalNote(
                severity: .warning,
                title: "No deployment history",
                message: "Cloudflare did not return deployment metadata for this script."
            ))
        }
        if let message = versions.errorMessage {
            notes.append(OperationalNote(
                severity: .warning,
                title: "Version history unavailable",
                message: message
            ))
        } else if self.versions.isEmpty {
            notes.append(OperationalNote(
                severity: .info,
                title: "No version history",
                message: "Cloudflare did not return version metadata for this script."
            ))
        }
        operationalNotes = notes
    }
}

// MARK: - Runtime configuration

nonisolated struct WorkerScriptSettings: Decodable, Sendable {
    nonisolated struct TailConsumer: Hashable, Decodable, Sendable {
        let service: String?
        let environment: String?
        let namespace: String?
    }

    let bindings: [WorkerBinding]?
    let compatibilityDate: String?
    let compatibilityFlags: [String]?
    let limits: JSONValue?
    let logpush: Bool?
    let observability: JSONValue?
    let placement: JSONValue?
    let tags: [String]?
    let tailConsumers: [TailConsumer]?
    let usageModel: String?

    enum CodingKeys: String, CodingKey {
        case bindings, limits, logpush, observability, placement, tags
        case compatibilityDate = "compatibility_date"
        case compatibilityFlags = "compatibility_flags"
        case tailConsumers = "tail_consumers"
        case usageModel = "usage_model"
    }

    var sortedBindings: [WorkerBinding] {
        (bindings ?? []).sorted { ($0.type, $0.name) < ($1.type, $1.name) }
    }

    var bindingTypeSummary: String? {
        Dictionary(grouping: bindings ?? [], by: \.type)
            .mapValues(\.count)
            .sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            .map { "\($0.key) \($0.value)" }
            .joined(separator: "  ·  ")
            .nonEmpty
    }
}

nonisolated struct WorkerScheduleList: Decodable, Sendable {
    let schedules: [WorkerCronSchedule]
}

nonisolated struct WorkerCronSchedule: Identifiable, Decodable, Sendable {
    let cron: String

    var id: String { cron }
}

nonisolated struct WorkerConfigurationSnapshot: Sendable {
    let settings: WorkerScriptSettings?
    /// Nil when the token cannot read cron triggers.
    let schedules: [WorkerCronSchedule]?
    let operationalNotes: [OperationalNote]

    init(
        settings: Result<WorkerScriptSettings, any Error>,
        schedules: Result<[WorkerCronSchedule], any Error>
    ) {
        self.settings = settings.value
        self.schedules = schedules.value

        var notes: [OperationalNote] = []
        if let message = settings.errorMessage {
            notes.append(OperationalNote(
                severity: .warning,
                title: "Runtime config visibility limited",
                message: message
            ))
        }
        if let message = schedules.errorMessage {
            notes.append(OperationalNote(severity: .warning, title: "Cron visibility limited", message: message))
        }
        operationalNotes = notes
    }
}

// MARK: - Exposure

nonisolated struct WorkerSubdomainStatus: Codable, Sendable, Equatable {
    var enabled: Bool
    var previewsEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case enabled
        case previewsEnabled = "previews_enabled"
    }
}

nonisolated struct AccountWorkersSubdomain: Decodable, Sendable, Equatable {
    let subdomain: String
}

nonisolated struct WorkerRoute: Identifiable, Decodable, Sendable {
    let id: String
    let pattern: String
    let script: String?
}

nonisolated struct WorkerDomain: Identifiable, Decodable, Sendable {
    let id: String
    let hostname: String
    let service: String?
    let zoneName: String?

    enum CodingKeys: String, CodingKey {
        case id, hostname, service
        case zoneName = "zone_name"
    }
}

nonisolated struct WorkerExposureSnapshot: Sendable {
    let subdomainStatus: WorkerSubdomainStatus
    /// The script's public workers.dev hostname. Nil when the account subdomain cannot be read.
    let workersDevHostname: String?
    /// Nil when no zone is selected or the token cannot read routes.
    let routes: [WorkerRoute]?
    /// Nil when the token cannot read custom domains.
    let domains: [WorkerDomain]?
    let operationalNotes: [OperationalNote]

    init(
        scriptName: String,
        subdomainStatus: WorkerSubdomainStatus,
        accountSubdomain: Result<AccountWorkersSubdomain, any Error>,
        routes: Result<[WorkerRoute], any Error>?,
        domains: Result<[WorkerDomain], any Error>
    ) {
        self.subdomainStatus = subdomainStatus
        workersDevHostname = accountSubdomain.value.map { "\(scriptName).\($0.subdomain).workers.dev" }
        self.routes = routes?.value?
            .filter { $0.script == scriptName }
            .sorted { $0.pattern.localizedStandardCompare($1.pattern) == .orderedAscending }
        self.domains = domains.value?
            .sorted { $0.hostname.localizedStandardCompare($1.hostname) == .orderedAscending }

        var notes: [OperationalNote] = []
        if let message = accountSubdomain.errorMessage {
            notes.append(OperationalNote(
                severity: .info,
                title: "workers.dev hostname unavailable",
                message: message
            ))
        }
        if let message = routes?.errorMessage {
            notes.append(OperationalNote(severity: .warning, title: "Route visibility limited", message: message))
        }
        if let message = domains.errorMessage {
            notes.append(OperationalNote(
                severity: .warning,
                title: "Custom domain visibility limited",
                message: message
            ))
        }
        if subdomainStatus.enabled, subdomainStatus.previewsEnabled == false {
            notes.append(OperationalNote(
                severity: .info,
                title: "Preview URLs disabled",
                message: "Preview builds cannot be opened through workers.dev preview URLs."
            ))
        }
        operationalNotes = notes
    }
}
