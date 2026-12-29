import SwiftUI

struct AccountView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(PagesViewModel.self) private var pages
    @Environment(WorkersViewModel.self) private var workers
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section("Account Overview") {
                    if let accountID = workspace.accountID {
                        IdentifierRow("Account ID", value: accountID)
                    }
                }

                section(
                    "Build & Deploy",
                    introduction: "Start here for deployable web properties and release-oriented workflows tied to your Cloudflare account.",
                    route: .pages,
                    row: CompactNavigationRow(
                        title: "Pages",
                        subtitle: "Projects, deployments, domains, and project-level operations.",
                        systemImage: "doc.richtext"
                    )
                )
                section(
                    "Compute",
                    introduction: "Open this section for serverless runtimes, routing exposure, rollout history, and runtime configuration.",
                    route: .workers,
                    row: CompactNavigationRow(
                        title: "Workers",
                        subtitle: "Scripts, exposure, releases, and runtime configuration.",
                        systemImage: "shippingbox"
                    )
                )
                section(
                    "Data Services",
                    introduction: "Open this area for stateful services such as object storage, databases, queues, and vector indexes.",
                    route: .dataServices,
                    row: CompactNavigationRow(
                        title: "Data Services",
                        subtitle: "KV, R2, D1, Queues, Vectorize, and Hyperdrive.",
                        systemImage: "internaldrive"
                    )
                )
            }
            .navigationTitle("Platform")
            .navigationDestination(for: AccountRoute.self, destination: destination)
        }
    }

    private func section(
        _ title: LocalizedStringResource,
        introduction: LocalizedStringResource,
        route: AccountRoute,
        row: CompactNavigationRow
    ) -> some View {
        Section {
            Text(introduction)
                .footnoteStyle()
            NavigationLink(value: route) { row }
        } header: {
            Text(title)
        }
    }

    @ViewBuilder
    private func destination(for route: AccountRoute) -> some View {
        switch route {
        case .pages:
            PagesCatalogView()
        case .workers:
            WorkersCatalogView()
        case .dataServices:
            DataServicesView()
        case .pagesProject(let id, let page):
            if let project = pages.projects.item(id: id) {
                pagesDestination(project, page: page)
            } else {
                ContentUnavailableView(
                    "Pages Project Not Available",
                    systemImage: "doc.richtext",
                    description: Text("Refresh Pages and try again.")
                )
            }
        case .worker(let scriptName, let page):
            if let worker = workers.summary(scriptName: scriptName) {
                workerDestination(worker, page: page)
            } else {
                ContentUnavailableView(
                    "Worker Not Available",
                    systemImage: "shippingbox",
                    description: Text("Refresh Workers and try again.")
                )
            }
        }
    }

    @ViewBuilder
    private func pagesDestination(_ project: PagesProject, page: AccountRoute.PagesPage) -> some View {
        switch page {
        case .detail:
            PagesProjectDetailView(project: project)
        case .deployments:
            PagesDeploymentsView(project: project)
        case .domains:
            PagesDomainsView(project: project)
        case .operations:
            PagesOperationsView(project: project) {
                path = NavigationPath([AccountRoute.pages])
            }
        }
    }

    @ViewBuilder
    private func workerDestination(_ worker: WorkerSummary, page: AccountRoute.WorkerPage) -> some View {
        switch page {
        case .detail:
            WorkerDetailView(worker: worker)
        case .exposure:
            WorkerExposureView(scriptName: worker.id)
        case .releases:
            WorkerReleasesView(scriptName: worker.id)
        case .configuration:
            WorkerConfigurationView(scriptName: worker.id)
        }
    }
}
