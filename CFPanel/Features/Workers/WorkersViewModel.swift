import Foundation
import Observation

@Observable
final class WorkersViewModel: WorkspaceScoped {
    private enum Resource {
        case scripts
        case routes
        case usage
    }

    private var scripts: [WorkerScript] = []
    /// Number of routes per script in the selected zone. Nil when they could not be loaded.
    private var routeCounts: [String: Int]?

    private(set) var usage: WorkersUsageSnapshot?
    private(set) var statusMessage: String?
    private(set) var usageStatusMessage: String?

    @ObservationIgnored private let workspace: Workspace
    private let loader = ResourceLoader<Resource>()

    init(workspace: Workspace) {
        self.workspace = workspace
        workspace.register(self)
    }

    var isRefreshing: Bool {
        loader.isActive
    }

    var summaries: [WorkerSummary] {
        scripts.map(summary)
    }

    func summary(scriptName: String) -> WorkerSummary? {
        scripts.first { $0.id == scriptName }.map(summary)
    }

    private func summary(of script: WorkerScript) -> WorkerSummary {
        WorkerSummary(script: script, routeCount: routeCounts.map { $0[script.id] ?? 0 })
    }

    /// Only the route counts depend on the zone, so switching zones keeps the scripts.
    func resetZoneState() {
        routeCounts = nil
        loader.forget(.routes)
    }

    func resetAccountState() {
        loader.reset()
        scripts = []
        routeCounts = nil
        usage = nil
        statusMessage = nil
        usageStatusMessage = nil
    }

    // MARK: - Catalog

    /// Loads scripts, route counts, and usage at the same time. Each part can fail on its own, because
    /// they need different token permissions.
    func refresh(force: Bool = false) async {
        async let scripts: Void = loadScripts(force: force)
        async let routes: Void = loadRouteCounts(force: force)
        async let usage: Void = loadUsage(force: force)
        _ = await (scripts, routes, usage)
    }

    private func loadScripts(force: Bool) async {
        do {
            try await workspace.loadAccountResource(.scripts, with: loader, force: force) { api, accountID in
                try await api.listWorkerScripts(accountID: accountID)
            } apply: { [self] in
                scripts = $0.sorted(byNewest: \.modifiedOn)
                statusMessage = $0.isEmpty ? "No Workers scripts found." : nil
            }
        } catch {
            guard error.isCancellation == false else { return }
            scripts = []
            statusMessage = Self.permissionMessage(for: error)
                ?? "Workers data is currently unavailable for this account."
        }
    }

    private func loadRouteCounts(force: Bool) async {
        await workspace.performLoad {
            do {
                try await workspace.loadZoneResource(.routes, with: loader, force: force) { api, zoneID in
                    try await api.listWorkerRoutes(zoneID: zoneID)
                } apply: { [self] routes in
                    routeCounts = routes.reduce(into: [:]) { counts, route in
                        route.script.map { counts[$0, default: 0] += 1 }
                    }
                }
            } catch CloudflareAPIError.unauthorized {
                // Cloudflare also answers 401 when only the route permission is missing. Do not sign out for that.
                routeCounts = nil
            }
        }
    }

    private func loadUsage(force: Bool) async {
        do {
            try await workspace.loadAccountResource(.usage, with: loader, force: force) { api, accountID in
                try await api.fetchWorkersUsage(accountID: accountID)
            } apply: { [self] in
                usage = $0
                usageStatusMessage = nil
            }
        } catch {
            guard error.isCancellation == false else { return }
            usage = nil
            usageStatusMessage = Self.permissionMessage(for: error)
                ?? "Workers usage metrics are currently unavailable."
        }
    }

    private static func permissionMessage(for error: any Error) -> String? {
        switch error {
        case CloudflareAPIError.unauthorized, CloudflareAPIError.httpStatus(403, _):
            return "Workers data is unavailable. Verify that this token has account-level Workers read access."
        case CloudflareAPIError.httpStatus(404, _):
            return "Workers data is unavailable for this account."
        case CloudflareAPIError.graphQL(let message)
            where message.localizedCaseInsensitiveContains("authentication")
            || message.localizedCaseInsensitiveContains("permission"):
            return "Workers usage metrics are unavailable. Verify that this token can access Workers analytics for the current account."
        default:
            return nil
        }
    }

    // MARK: - Releases and configuration

    func loadReleases(of scriptName: String) async throws -> WorkerReleaseSnapshot {
        let (api, accountID) = (workspace.api, try workspace.requireAccountID())
        async let deployments = Result {
            try await api.listWorkerDeployments(accountID: accountID, scriptName: scriptName)
        }
        async let versions = Result {
            try await api.listWorkerVersions(accountID: accountID, scriptName: scriptName)
        }
        return await WorkerReleaseSnapshot(deployments: deployments, versions: versions)
    }

    func loadVersion(_ version: WorkerVersion, of scriptName: String) async throws -> WorkerVersionDetail {
        try await workspace.api.fetchWorkerVersion(
            accountID: workspace.requireAccountID(),
            scriptName: scriptName,
            versionID: version.id
        )
    }

    func loadConfiguration(of scriptName: String) async throws -> WorkerConfigurationSnapshot {
        let (api, accountID) = (workspace.api, try workspace.requireAccountID())
        async let settings = Result {
            try await api.fetchWorkerSettings(accountID: accountID, scriptName: scriptName)
        }
        async let schedules = Result {
            try await api.fetchWorkerSchedules(accountID: accountID, scriptName: scriptName)
        }
        return await WorkerConfigurationSnapshot(settings: settings, schedules: schedules)
    }

    // MARK: - Exposure

    func loadExposure(of scriptName: String) async throws -> WorkerExposureSnapshot {
        let (api, accountID, zoneID) = (workspace.api, try workspace.requireAccountID(), workspace.selectedZoneID)
        async let subdomain = api.fetchWorkerSubdomain(accountID: accountID, scriptName: scriptName)
        async let accountSubdomain = Result {
            try await api.fetchAccountWorkersSubdomain(accountID: accountID)
        }
        async let domains = Result {
            try await api.listWorkerDomains(accountID: accountID, service: scriptName, zoneID: zoneID)
        }
        var routes: Result<[WorkerRoute], any Error>?
        if let zoneID {
            routes = await Result { try await api.listWorkerRoutes(zoneID: zoneID) }
        }

        return try await WorkerExposureSnapshot(
            scriptName: scriptName,
            subdomainStatus: subdomain,
            accountSubdomain: accountSubdomain,
            routes: routes,
            domains: domains
        )
    }

    func updateSubdomain(of scriptName: String, to status: WorkerSubdomainStatus) async throws {
        try await workspace.api.updateWorkerSubdomain(
            accountID: workspace.requireAccountID(),
            scriptName: scriptName,
            status: status
        )
    }

    func deleteSubdomain(of scriptName: String) async throws {
        try await DangerousActionAuthorizer.authorize(
            reason: "Confirm deletion of the workers.dev route for \(scriptName)."
        )
        try await workspace.api.deleteWorkerSubdomain(
            accountID: workspace.requireAccountID(),
            scriptName: scriptName
        )
    }

    func addRoute(_ pattern: String, to scriptName: String) async throws {
        try await workspace.api.createWorkerRoute(
            zoneID: workspace.requireZoneID(),
            pattern: pattern,
            scriptName: scriptName
        )
        await loadRouteCounts(force: true)
    }

    func updateRoute(_ route: WorkerRoute, pattern: String, scriptName: String) async throws {
        try await workspace.api.updateWorkerRoute(
            zoneID: workspace.requireZoneID(),
            routeID: route.id,
            pattern: pattern,
            scriptName: scriptName
        )
    }

    func deleteRoute(_ route: WorkerRoute) async throws {
        let zoneID = try workspace.requireZoneID()
        try await DangerousActionAuthorizer.authorize(reason: "Confirm deletion of Worker route \(route.pattern).")
        try await workspace.api.deleteWorkerRoute(zoneID: zoneID, routeID: route.id)
        await loadRouteCounts(force: true)
    }

    func attachDomain(_ hostname: String, to scriptName: String) async throws {
        try await workspace.api.attachWorkerDomain(
            accountID: workspace.requireAccountID(),
            hostname: hostname,
            service: scriptName,
            zoneID: workspace.requireZoneID()
        )
    }

    func deleteDomain(_ domain: WorkerDomain) async throws {
        try await DangerousActionAuthorizer.authorize(
            reason: "Confirm deletion of Worker custom domain \(domain.hostname)."
        )
        try await workspace.api.deleteWorkerDomain(accountID: workspace.requireAccountID(), domainID: domain.id)
    }
}
