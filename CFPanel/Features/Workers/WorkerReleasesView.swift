import SwiftUI

struct WorkerReleasesView: View {
    @Environment(WorkersViewModel.self) private var workers
    let scriptName: String

    @State private var loader = ScreenLoader<WorkerReleaseSnapshot>()
    @State private var selectedVersion: WorkerVersion?

    var body: some View {
        List {
            Section("Script") {
                LabeledContent("Script", value: scriptName)
            }

            OperationalNotesSection(notes: loader.value?.operationalNotes ?? [])
            MessageSection(message: loader.errorMessage)
            deploymentsSection
            versionsSection
        }
        .navigationTitle("Deployments")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $selectedVersion) { version in
            NavigationStack {
                WorkerVersionDetailView(scriptName: scriptName, version: version)
            }
        }
    }

    private var deploymentsSection: some View {
        Section("Deployments") {
            if let deployments = loader.value?.deployments, deployments.isEmpty == false {
                ForEach(deployments) { deployment in
                    WorkerDeploymentRow(deployment: deployment)
                }
            } else if loader.isLoadingInitially {
                ProgressView("Loading Deployments")
            } else {
                Text("No deployment history available.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var versionsSection: some View {
        Section("Versions") {
            if let snapshot = loader.value, snapshot.versions.isEmpty == false {
                // Only the newest deployment receives traffic. Older ones say what a version used to get.
                let live = snapshot.deployments.first?.versions ?? []
                ForEach(snapshot.versions) { version in
                    Button {
                        selectedVersion = version
                    } label: {
                        WorkerVersionRow(
                            version: version,
                            trafficShare: live.first { $0.id == version.id }?.trafficShare
                        )
                    }
                    .buttonStyle(.plain)
                }
            } else if loader.isLoadingInitially {
                ProgressView("Loading Versions")
            } else {
                Text("No version history returned.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func load() async {
        await loader.load { try await workers.loadReleases(of: scriptName) }
    }
}

private struct WorkerDeploymentRow: View {
    let deployment: WorkerDeployment

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(deployment.source?.humanized ?? "Deployment")
                        .font(.subheadline.weight(.semibold))
                    if let strategy = deployment.strategy?.nonEmpty {
                        Text(strategy.humanized)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)

                Spacer(minLength: 0)

                if let triggeredBy = deployment.annotations?.triggeredBy?.nonEmpty {
                    Text(triggeredBy.humanized)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.blue)
                        .lineLimit(1)
                }
            }

            Text(deployment.id)
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            if let createdOn = deployment.createdOn {
                Text(createdOn.shortDateTime)
                    .footnoteStyle()
            }

            Group {
                if let authorEmail = deployment.authorEmail?.nonEmpty {
                    Text(authorEmail)
                }
                if let message = deployment.annotations?.message?.nonEmpty {
                    Text(message)
                        .lineLimit(2)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            ForEach(deployment.versions) { version in
                HStack(spacing: 12) {
                    Text(version.id.middleEllipsizedToken)
                        .font(.system(.caption, design: .monospaced))
                    Spacer(minLength: 0)
                    Text(version.trafficShare)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct WorkerVersionRow: View {
    let version: WorkerVersion
    /// Share of current traffic. Nil when the version is not deployed.
    let trafficShare: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(version.title)
                        .font(.subheadline.weight(.semibold))
                    Text(version.id)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer(minLength: 0)

                if let trafficShare {
                    Text(trafficShare)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                }
            }

            Group {
                if let source = version.metadata?.source?.nonEmpty {
                    Text(source.humanized)
                }
                if let authorEmail = version.metadata?.authorEmail?.nonEmpty {
                    Text(authorEmail)
                }
                if let message = version.annotations?.message?.nonEmpty {
                    Text(message)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .contentShape(.rect)
    }
}
