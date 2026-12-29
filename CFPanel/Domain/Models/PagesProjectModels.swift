import Foundation

nonisolated struct PagesProject: Identifiable, Decodable, Sendable {
    let id: String
    let name: String
    let subdomain: String?
    let productionBranch: String?
    let canonicalDeployment: PagesDeployment?

    enum CodingKeys: String, CodingKey {
        case id, name, subdomain
        case productionBranch = "production_branch"
        case canonicalDeployment = "canonical_deployment"
    }

    var latestStatusText: String {
        canonicalDeployment?.latestStage?.displayText ?? "No production deployment"
    }

    var lastDeploymentDate: Date? {
        canonicalDeployment?.lastActivity
    }

    var isHealthy: Bool {
        canonicalDeployment?.health == .healthy
    }

    var badgeText: String {
        guard let canonicalDeployment else { return "Missing" }
        return canonicalDeployment.health == .healthy ? "Live" : canonicalDeployment.health.title
    }
}

nonisolated enum PagesDeploymentHealth: Sendable {
    case healthy
    case inProgress
    case failed
    case unknown

    var title: String {
        switch self {
        case .healthy: "Healthy"
        case .inProgress: "Building"
        case .failed: "Failed"
        case .unknown: "Unknown"
        }
    }
}

nonisolated struct PagesDeployment: Identifiable, Decodable, Sendable {
    let id: String
    let shortID: String?
    let url: String?
    let environment: String?
    let createdOn: Date?
    let modifiedOn: Date?
    let latestStage: Stage?

    enum CodingKeys: String, CodingKey {
        case id, url, environment
        case shortID = "short_id"
        case createdOn = "created_on"
        case modifiedOn = "modified_on"
        case latestStage = "latest_stage"
    }

    nonisolated struct Stage: Decodable, Sendable {
        let name: String?
        let status: String?

        var displayText: String {
            [name?.nonEmpty?.humanized, status?.nonEmpty?.humanized ?? "Unknown"]
                .compactMap(\.self)
                .joined(separator: " • ")
        }

        var health: PagesDeploymentHealth {
            switch status?.trimmed.lowercased() {
            case "success", "active", "deployed", "complete", "completed":
                .healthy
            case "queued", "pending", "idle", "building", "initializing", "deploying", "running", "in_progress":
                .inProgress
            case "failure", "failed", "error", "errored", "canceled", "cancelled":
                .failed
            default:
                .unknown
            }
        }
    }

    var health: PagesDeploymentHealth {
        latestStage?.health ?? .unknown
    }

    var lastActivity: Date? {
        modifiedOn ?? createdOn
    }

    var statusTitle: String {
        latestStage?.displayText ?? "Unknown Status"
    }

    var environmentTitle: String {
        environment?.nonEmpty?.humanized ?? "Unknown"
    }

    var isProduction: Bool {
        environment?.lowercased() == "production"
    }

    var canRollback: Bool {
        isProduction && health == .healthy
    }

    var destination: URL? {
        url.flatMap { URL(string: $0.hasPrefix("http") ? $0 : "https://\($0)") }
    }
}

nonisolated struct PagesEnvironmentSummary: Sendable {
    let title: String
    let latestDeployment: PagesDeployment?
    let healthyCount: Int
    let failedCount: Int
    let inProgressCount: Int

    /// `deployments` must be sorted from newest to oldest.
    init(title: String, deployments: [PagesDeployment]) {
        self.title = title
        latestDeployment = deployments.first
        healthyCount = deployments.count { $0.health == .healthy }
        failedCount = deployments.count { $0.health == .failed }
        inProgressCount = deployments.count { $0.health == .inProgress }
    }

    var badgeText: String {
        latestDeployment?.health.title ?? "Missing"
    }

    var statusText: String {
        latestDeployment?.statusTitle ?? "No deployment history"
    }

    var operationalNotes: [OperationalNote] {
        let environment = title.lowercased()
        guard let latestDeployment else {
            return [
                OperationalNote(
                    severity: .warning,
                    title: "No \(environment) deployments",
                    message: "Cloudflare did not return any \(environment) deployment history."
                )
            ]
        }

        var notes: [OperationalNote] = []
        if latestDeployment.health == .failed {
            notes.append(OperationalNote(
                severity: .critical,
                title: "\(title) deployment failed",
                message: "The latest \(environment) deployment is not healthy and needs attention."
            ))
        }
        if healthyCount == 0, failedCount > 0 {
            notes.append(OperationalNote(
                severity: .warning,
                title: "No healthy \(environment) deployment",
                message: "Every visible \(environment) deployment is either failed, building, or unknown."
            ))
        }
        if inProgressCount > 0 {
            notes.append(OperationalNote(
                severity: .info,
                title: "\(title) deployment in progress",
                message: "Cloudflare is still processing at least one \(environment) deployment."
            ))
        }
        return notes
    }
}
