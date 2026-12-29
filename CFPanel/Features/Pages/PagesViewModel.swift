import Foundation
import Observation

@Observable
final class PagesViewModel {
    let projects: AccountCatalog<PagesProject>

    @ObservationIgnored private let workspace: Workspace

    init(workspace: Workspace) {
        self.workspace = workspace
        projects = AccountCatalog(workspace: workspace, emptyMessage: "No Pages projects found.") { api, accountID in
            try await api.listPagesProjects(accountID: accountID).sorted(byNewest: \.lastDeploymentDate)
        }
    }

    func loadDeployments(project: PagesProject) async throws -> [PagesDeployment] {
        try await workspace.api
            .listPagesDeployments(accountID: workspace.requireAccountID(), projectName: project.name)
            .sorted(byNewest: \.createdOn)
    }

    func loadLogs(projectName: String, deploymentID: String) async throws -> PagesDeploymentLogs {
        try await workspace.api.fetchPagesDeploymentLogs(
            accountID: workspace.requireAccountID(),
            projectName: projectName,
            deploymentID: deploymentID
        )
    }

    func retry(_ deployment: PagesDeployment, project: PagesProject) async throws {
        try await workspace.api.retryPagesDeployment(
            accountID: workspace.requireAccountID(),
            projectName: project.name,
            deploymentID: deployment.id
        )
    }

    func rollBack(to deployment: PagesDeployment, project: PagesProject) async throws {
        try await DangerousActionAuthorizer.authorize(reason: "Confirm rollback of Pages project \(project.name).")
        try await workspace.api.rollbackPagesDeployment(
            accountID: workspace.requireAccountID(),
            projectName: project.name,
            deploymentID: deployment.id
        )
    }

    func delete(_ deployment: PagesDeployment, project: PagesProject) async throws {
        try await DangerousActionAuthorizer.authorize(
            reason: "Confirm deletion of Pages deployment \(deployment.id)."
        )
        try await workspace.api.deletePagesDeployment(
            accountID: workspace.requireAccountID(),
            projectName: project.name,
            deploymentID: deployment.id
        )
    }

    // MARK: - Domains

    func loadDomains(project: PagesProject) async throws -> [PagesProjectDomain] {
        try await workspace.api
            .listPagesDomains(accountID: workspace.requireAccountID(), projectName: project.name)
            .sorted {
                if ($0.health == .active) != ($1.health == .active) {
                    return $0.health == .active
                }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
    }

    func addDomain(_ name: String, project: PagesProject) async throws {
        try await workspace.api.createPagesDomain(
            accountID: workspace.requireAccountID(),
            projectName: project.name,
            domainName: name
        )
    }

    func retryValidation(of domain: PagesProjectDomain, project: PagesProject) async throws {
        try await workspace.api.retryPagesDomainValidation(
            accountID: workspace.requireAccountID(),
            projectName: project.name,
            domainName: domain.name
        )
    }

    func delete(_ domain: PagesProjectDomain, project: PagesProject) async throws {
        try await DangerousActionAuthorizer.authorize(
            reason: "Confirm deletion of Pages custom domain \(domain.name)."
        )
        try await workspace.api.deletePagesDomain(
            accountID: workspace.requireAccountID(),
            projectName: project.name,
            domainName: domain.name
        )
    }

    // MARK: - Project

    func purgeBuildCache(project: PagesProject) async throws {
        try await DangerousActionAuthorizer.authorize(
            reason: "Confirm purging Pages build cache for \(project.name)."
        )
        try await workspace.api.purgePagesBuildCache(
            accountID: workspace.requireAccountID(),
            projectName: project.name
        )
    }

    func delete(_ project: PagesProject) async throws {
        try await DangerousActionAuthorizer.authorize(reason: "Confirm deletion of Pages project \(project.name).")
        try await workspace.api.deletePagesProject(
            accountID: workspace.requireAccountID(),
            projectName: project.name
        )
        await projects.refresh(force: true)
    }
}
