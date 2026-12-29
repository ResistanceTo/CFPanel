import SwiftUI

struct PagesDeploymentsView: View {
    @Environment(PagesViewModel.self) private var pages
    @AppStorage(DangerousOperationsSettings.advancedModeStorageKey) private var isDangerousModeEnabled = false
    let project: PagesProject

    @State private var loader = ScreenLoader<[PagesDeployment]>()
    @State private var action = ScreenAction()
    @State private var deploymentForLogs: PagesDeployment?
    @State private var deploymentPendingDeletion: PagesDeployment?
    @State private var deploymentPendingRollback: PagesDeployment?

    var body: some View {
        let deployments = loader.value ?? []
        let production = deployments.filter(\.isProduction)
        let preview = deployments.filter { $0.isProduction == false }

        List {
            Section("Project") {
                LabeledContent("Name", value: project.name)
                if let productionBranch = project.productionBranch {
                    LabeledContent("Production Branch", value: productionBranch)
                }
            }

            if loader.value != nil {
                environmentSections(
                    PagesEnvironmentSummary(title: "Production", deployments: production),
                    PagesEnvironmentSummary(title: "Preview", deployments: preview)
                )
            }

            MessageSection(message: action.message)

            if deployments.isEmpty {
                Section("Deployments") {
                    if loader.isLoading {
                        ProgressView("Loading Deployments")
                    } else {
                        Text(loader.errorMessage ?? String(localized: "No deployment history available."))
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                MessageSection("Error", message: loader.errorMessage)
                deploymentsSection("Production Deployments", deployments: production)
                deploymentsSection("Preview Deployments", deployments: preview)
            }
        }
        .navigationTitle("Deployments")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $deploymentForLogs) { deployment in
            NavigationStack {
                PagesDeploymentLogsView(projectName: project.name, deployment: deployment)
            }
        }
        .countdownConfirmationDialog(
            "Delete this deployment?",
            presenting: $deploymentPendingDeletion,
            message: deletionMessage,
            actionTitle: "Delete Deployment"
        ) { deployment in
            run {
                try await pages.delete(deployment, project: project)
                return "Deployment deleted."
            }
        }
        .countdownConfirmationDialog(
            "Rollback to this deployment?",
            presenting: $deploymentPendingRollback,
            message: rollbackMessage,
            actionTitle: "Rollback Deployment"
        ) { deployment in
            run {
                try await pages.rollBack(to: deployment, project: project)
                return "Rollback submitted."
            }
        }
    }

    @ViewBuilder
    private func environmentSections(
        _ production: PagesEnvironmentSummary,
        _ preview: PagesEnvironmentSummary
    ) -> some View {
        Section("Environment Status") {
            PagesEnvironmentRow(summary: production)
            PagesEnvironmentRow(summary: preview)
        }
        OperationalNotesSection(notes: production.operationalNotes + preview.operationalNotes)
    }

    @ViewBuilder
    private func deploymentsSection(_ title: LocalizedStringResource, deployments: [PagesDeployment]) -> some View {
        if deployments.isEmpty == false {
            Section {
                ForEach(deployments) { deployment in
                    row(for: deployment)
                }
            } header: {
                Text(title)
            }
        }
    }

    private func row(for deployment: PagesDeployment) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(deployment.statusTitle)
                        .font(.subheadline.weight(.semibold))
                    Text(deployment.environmentTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                StatusBadge(title: deployment.health.title, tint: deployment.health.tint)
            }

            if let url = deployment.url, let destination = deployment.destination {
                Link(url, destination: destination)
                    .font(.system(.footnote, design: .monospaced))
            }

            if let createdOn = deployment.createdOn {
                Text(createdOn.shortDateTime)
                    .footnoteStyle()
            }

            HStack(spacing: 16) {
                Button("Logs") { deploymentForLogs = deployment }

                Group {
                    Button("Retry") {
                        run {
                            try await pages.retry(deployment, project: project)
                            return "Deployment retry submitted."
                        }
                    }
                    if deployment.canRollback {
                        Button("Rollback") { deploymentPendingRollback = deployment }
                    }
                    if isDangerousModeEnabled {
                        Button("Delete", role: .destructive) { deploymentPendingDeletion = deployment }
                    }
                }
                .disabled(action.isRunning)
            }
            .buttonStyle(.borderless)
            .font(.caption.weight(.semibold))
        }
        .padding(.vertical, 4)
    }

    private func load() async {
        await loader.load { try await pages.loadDeployments(project: project) }
    }

    private func run(_ operation: @escaping () async throws -> String) {
        Task {
            await action.run(operation)
            await load()
        }
    }

    private func rollbackMessage(for deployment: PagesDeployment) -> String {
        DangerousOperationMessage.liveChange(
            resource: "Pages deployment",
            name: project.name,
            from: "current \(deployment.environmentTitle) deployment",
            to: deployment.createdOn?.shortDateTime ?? deployment.id,
            impact: "Cloudflare will route \(deployment.environmentTitle.lowercased()) traffic back to this deployment. Visitors can immediately see older code or assets."
        )
    }

    private func deletionMessage(for deployment: PagesDeployment) -> String {
        DangerousOperationMessage.destructive(
            resource: "Pages deployment",
            name: deployment.id,
            scope: "\(project.name) / \(deployment.environmentTitle)",
            impact: "Cloudflare will remove the deployment record created \(deployment.createdOn?.shortDateTime ?? "earlier"). Logs and rollback access for this deployment can disappear."
        )
    }
}

private struct PagesEnvironmentRow: View {
    let summary: PagesEnvironmentSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(summary.title)
                        .font(.subheadline.weight(.semibold))
                    Text(summary.statusText)
                        .footnoteStyle()
                }

                Spacer(minLength: 0)

                StatusBadge(title: summary.badgeText, tint: summary.latestDeployment?.health.tint ?? .orange)
            }

            Group {
                HStack(spacing: 12) {
                    Text("\(summary.healthyCount) healthy")
                    Text("\(summary.failedCount) failed")
                    Text("\(summary.inProgressCount) active")
                }
                if let date = summary.latestDeployment?.lastActivity {
                    Text("Updated \(date.formatted(.relative(presentation: .named)))")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
