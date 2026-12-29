import SwiftUI

struct PagesOperationsView: View {
    @Environment(PagesViewModel.self) private var pages
    @AppStorage(DangerousOperationsSettings.advancedModeStorageKey) private var isDangerousModeEnabled = false
    let project: PagesProject
    let onProjectDeleted: () -> Void

    @State private var action = ScreenAction()
    @State private var isConfirmingDeletion = false
    @State private var isConfirmingCachePurge = false

    var body: some View {
        Form {
            Section("Project") {
                LabeledContent("Name", value: project.name)
                if let productionBranch = project.productionBranch {
                    LabeledContent("Production Branch", value: productionBranch)
                }
            }

            Section("Operations") {
                Button("Purge Build Cache") {
                    isConfirmingCachePurge = true
                }
            }

            if isDangerousModeEnabled {
                Section {
                    Button("Delete Project", role: .destructive) {
                        isConfirmingDeletion = true
                    }
                } header: {
                    Text("Danger Zone")
                } footer: {
                    Text("Deleting a project is destructive and should be used only when you are sure the project is no longer needed.")
                }
            }

            MessageSection(message: action.message)
        }
        .disabled(action.isRunning)
        .navigationTitle("Project Operations")
        .navigationBarTitleDisplayMode(.inline)
        .countdownConfirmationDialog(
            "Delete this Pages project?",
            isPresented: $isConfirmingDeletion,
            message: DangerousOperationMessage.destructive(
                resource: "Pages project",
                name: project.name,
                impact: "Cloudflare will delete the project, deployments, and project-level configuration visible to this token."
            ),
            actionTitle: "Delete Project"
        ) {
            Task {
                await action.run {
                    try await pages.delete(project)
                    onProjectDeleted()
                    return nil
                }
            }
        }
        .countdownConfirmationDialog(
            "Purge Pages build cache?",
            isPresented: $isConfirmingCachePurge,
            message: DangerousOperationMessage.destructive(
                resource: "Pages build cache",
                name: project.name,
                impact: "Cloudflare will clear build cache. The next build can take longer and re-fetch dependencies.",
                irreversible: false
            ),
            actionTitle: "Purge Build Cache"
        ) {
            Task {
                await action.run {
                    try await pages.purgeBuildCache(project: project)
                    return "Build cache purge submitted."
                }
            }
        }
    }
}
