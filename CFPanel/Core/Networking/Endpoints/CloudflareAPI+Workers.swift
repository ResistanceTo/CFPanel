import Foundation

extension CloudflareAPI {
    func listWorkerScripts(accountID: String) async throws -> [WorkerScript] {
        try await fetchList(.account(accountID, "workers", "scripts"))
    }

    // MARK: - Releases and configuration

    func listWorkerDeployments(accountID: String, scriptName: String) async throws -> [WorkerDeployment] {
        let response: WorkerDeploymentList = try await fetch(
            .account(accountID, "workers", "scripts", scriptName, "deployments")
        )
        return response.deployments
    }

    func listWorkerVersions(accountID: String, scriptName: String) async throws -> [WorkerVersion] {
        try await fetchAll(
            .account(accountID, "workers", "scripts", scriptName, "versions"),
            .pages(of: 100)
        ) { (page: WorkerVersionPage) in
            page.items ?? []
        }
    }

    func fetchWorkerVersion(
        accountID: String,
        scriptName: String,
        versionID: String
    ) async throws -> WorkerVersionDetail {
        try await fetch(.account(accountID, "workers", "scripts", scriptName, "versions", versionID))
    }

    func fetchWorkerSchedules(accountID: String, scriptName: String) async throws -> [WorkerCronSchedule] {
        let response: WorkerScheduleList = try await fetch(
            .account(accountID, "workers", "scripts", scriptName, "schedules")
        )
        return response.schedules
    }

    func fetchWorkerSettings(accountID: String, scriptName: String) async throws -> WorkerScriptSettings {
        try await fetch(.account(accountID, "workers", "scripts", scriptName, "settings"))
    }

    // MARK: - workers.dev

    func fetchAccountWorkersSubdomain(accountID: String) async throws -> AccountWorkersSubdomain {
        try await fetch(.account(accountID, "workers", "subdomain"))
    }

    func fetchWorkerSubdomain(accountID: String, scriptName: String) async throws -> WorkerSubdomainStatus {
        try await fetch(.account(accountID, "workers", "scripts", scriptName, "subdomain"))
    }

    func updateWorkerSubdomain(accountID: String, scriptName: String, status: WorkerSubdomainStatus) async throws {
        try await execute(
            .post,
            .account(accountID, "workers", "scripts", scriptName, "subdomain"),
            body: .json(status)
        )
    }

    func deleteWorkerSubdomain(accountID: String, scriptName: String) async throws {
        try await execute(.delete, .account(accountID, "workers", "scripts", scriptName, "subdomain"))
    }

    // MARK: - Routes

    func listWorkerRoutes(zoneID: String) async throws -> [WorkerRoute] {
        try await fetchList(.zone(zoneID, "workers", "routes"))
    }

    func createWorkerRoute(zoneID: String, pattern: String, scriptName: String) async throws {
        try await execute(
            .post,
            .zone(zoneID, "workers", "routes"),
            body: .json(["pattern": pattern, "script": scriptName])
        )
    }

    func updateWorkerRoute(zoneID: String, routeID: String, pattern: String, scriptName: String) async throws {
        try await execute(
            .put,
            .zone(zoneID, "workers", "routes", routeID),
            body: .json(["pattern": pattern, "script": scriptName])
        )
    }

    func deleteWorkerRoute(zoneID: String, routeID: String) async throws {
        try await execute(.delete, .zone(zoneID, "workers", "routes", routeID))
    }

    // MARK: - Custom domains

    func listWorkerDomains(accountID: String, service: String, zoneID: String?) async throws -> [WorkerDomain] {
        var query = [URLQueryItem(name: "service", value: service)]
        if let zoneID {
            query.append(URLQueryItem(name: "zone_id", value: zoneID))
        }
        return try await fetchList(.account(accountID, "workers", "domains").setting(query: query))
    }

    func attachWorkerDomain(accountID: String, hostname: String, service: String, zoneID: String) async throws {
        try await execute(
            .put,
            .account(accountID, "workers", "domains"),
            body: .json(["hostname": hostname, "service": service, "zone_id": zoneID])
        )
    }

    func deleteWorkerDomain(accountID: String, domainID: String) async throws {
        try await execute(.delete, .account(accountID, "workers", "domains", domainID))
    }
}
