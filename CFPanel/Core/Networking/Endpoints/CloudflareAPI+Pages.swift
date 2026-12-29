import Foundation

extension CloudflareAPI {
    func listPagesProjects(accountID: String) async throws -> [PagesProject] {
        try await fetchAll(.account(accountID, "pages", "projects"), .pages(of: 10))
    }

    func deletePagesProject(accountID: String, projectName: String) async throws {
        try await execute(.delete, .account(accountID, "pages", "projects", projectName))
    }

    func purgePagesBuildCache(accountID: String, projectName: String) async throws {
        try await execute(.post, .account(accountID, "pages", "projects", projectName, "purge_build_cache"))
    }

    // MARK: - Deployments

    /// Returns the latest page only. Projects can have thousands of deployments.
    func listPagesDeployments(accountID: String, projectName: String) async throws -> [PagesDeployment] {
        try await fetchList(.account(accountID, "pages", "projects", projectName, "deployments"))
    }

    func retryPagesDeployment(accountID: String, projectName: String, deploymentID: String) async throws {
        try await execute(
            .post,
            .account(accountID, "pages", "projects", projectName, "deployments", deploymentID, "retry")
        )
    }

    func rollbackPagesDeployment(accountID: String, projectName: String, deploymentID: String) async throws {
        try await execute(
            .post,
            .account(accountID, "pages", "projects", projectName, "deployments", deploymentID, "rollback")
        )
    }

    func deletePagesDeployment(accountID: String, projectName: String, deploymentID: String) async throws {
        try await execute(
            .delete,
            .account(accountID, "pages", "projects", projectName, "deployments", deploymentID)
        )
    }

    func fetchPagesDeploymentLogs(
        accountID: String,
        projectName: String,
        deploymentID: String
    ) async throws -> PagesDeploymentLogs {
        try await fetch(
            .account(accountID, "pages", "projects", projectName, "deployments", deploymentID, "history", "logs")
        )
    }

    // MARK: - Domains

    func listPagesDomains(accountID: String, projectName: String) async throws -> [PagesProjectDomain] {
        try await fetchList(.account(accountID, "pages", "projects", projectName, "domains"))
    }

    func createPagesDomain(accountID: String, projectName: String, domainName: String) async throws {
        try await execute(
            .post,
            .account(accountID, "pages", "projects", projectName, "domains"),
            body: .json(["name": domainName])
        )
    }

    func retryPagesDomainValidation(accountID: String, projectName: String, domainName: String) async throws {
        try await execute(.patch, .account(accountID, "pages", "projects", projectName, "domains", domainName))
    }

    func deletePagesDomain(accountID: String, projectName: String, domainName: String) async throws {
        try await execute(.delete, .account(accountID, "pages", "projects", projectName, "domains", domainName))
    }
}
