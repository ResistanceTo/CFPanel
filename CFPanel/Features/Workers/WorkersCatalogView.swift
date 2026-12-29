import SwiftUI

struct WorkersCatalogView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(WorkersViewModel.self) private var workers

    var body: some View {
        let summaries = workers.summaries

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Scripts")
                        .font(.headline)
                    Text("Start with account-level usage, then drill into script inventory, routes, releases, and runtime details.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .surfaceCard()

                WorkersUsageCard(
                    usage: workers.usage,
                    scriptCount: summaries.count,
                    message: workers.usageStatusMessage,
                    isRefreshing: workers.isRefreshing
                )
                scriptsCard(summaries)
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Workers")
        .task(id: workspace.selectedZoneID) { await workers.refresh() }
        .refreshable { await workers.refresh(force: true) }
    }

    private func scriptsCard(_ summaries: [WorkerSummary]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Workers")
                .font(.headline)

            if summaries.isEmpty {
                if let message = workers.statusMessage {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if workers.isRefreshing {
                    ProgressView("Loading Workers")
                }
            } else {
                HStack(spacing: 12) {
                    StatPill(title: "Scripts", value: summaries.count.formatted())
                    StatPill(
                        title: "Zone Routes",
                        value: summaries.reduce(0) { $0 + ($1.routeCount ?? 0) }.formatted()
                    )
                }

                LazyVStack(spacing: 16) {
                    ForEach(summaries) { worker in
                        NavigationLink(value: AccountRoute.worker(scriptName: worker.id, .detail)) {
                            row(for: worker)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .surfaceCard()
    }

    private func row(for worker: WorkerSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(worker.id)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let date = worker.lastModified {
                        Text("Updated \(date.formatted(.relative(presentation: .named)))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)

                if worker.hasRoutes {
                    StatusBadge(title: "Reachable", tint: .green)
                }
            }

            Text(worker.routeSummary)
                .footnoteStyle()

            if let usageModel = worker.script.usageModel?.nonEmpty {
                Text(usageModel)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .insetCard()
    }
}
