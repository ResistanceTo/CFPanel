import SwiftUI

struct PagesDeploymentLogsView: View {
    @Environment(PagesViewModel.self) private var pages
    let projectName: String
    let deployment: PagesDeployment

    @State private var loader = ScreenLoader<PagesDeploymentLogs>()

    var body: some View {
        List {
            Section("Deployment") {
                LabeledContent("ID", value: deployment.shortID ?? deployment.id)
                LabeledContent("Environment", value: deployment.environmentTitle)
                LabeledContent("Status", value: deployment.statusTitle)
                if let logs = loader.value {
                    LabeledContent("Log Entries", value: logs.total.formatted())
                }
            }

            Section("Logs") {
                if loader.isLoadingInitially {
                    ProgressView("Loading Logs")
                } else if let errorMessage = loader.errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.secondary)
                } else if let lines = loader.value?.lines, lines.isEmpty == false {
                    ForEach(lines) { line in
                        VStack(alignment: .leading, spacing: 2) {
                            if let timestamp = line.timestamp {
                                Text(timestamp.formatted(date: .omitted, time: .standard))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            CodeText(text: line.text)
                        }
                    }
                } else {
                    Text("No deployment logs returned.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Deployment Logs")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        await loader.load { try await pages.loadLogs(projectName: projectName, deploymentID: deployment.id) }
    }
}
