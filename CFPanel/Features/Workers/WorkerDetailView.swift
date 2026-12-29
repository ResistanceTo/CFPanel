import SwiftUI

struct WorkerDetailView: View {
    let worker: WorkerSummary

    var body: some View {
        List {
            Section("Script") {
                LabeledContent("Script", value: worker.id)
                if let lastModified = worker.lastModified {
                    LabeledContent("Updated", value: lastModified.shortDateTime)
                }
                if let usageModel = worker.script.usageModel?.nonEmpty {
                    LabeledContent("Usage Model", value: usageModel)
                }
                if let hasAssets = worker.script.hasAssets {
                    LabeledContent("Static Assets", value: hasAssets ? "Attached" : "None")
                }
                if let hasModules = worker.script.hasModules {
                    LabeledContent("Modules", value: hasModules ? "Enabled" : "Disabled")
                }
                LabeledContent("Zone Routes", value: worker.routeSummary)
            }

            Section("Runtime Menus") {
                NavigationLink(value: AccountRoute.worker(scriptName: worker.id, .exposure)) {
                    DetailedMenuRow(
                        title: "Exposure Management",
                        detail: "Load workers.dev state, routes, and custom domains only when you open this page."
                    )
                }
                NavigationLink(value: AccountRoute.worker(scriptName: worker.id, .releases)) {
                    DetailedMenuRow(
                        title: "Deployments & Versions",
                        detail: "Load deployment history and version metadata without fetching runtime configuration."
                    )
                }
                NavigationLink(value: AccountRoute.worker(scriptName: worker.id, .configuration)) {
                    DetailedMenuRow(
                        title: "Runtime Configuration",
                        detail: "Load bindings, compatibility, observability, and cron triggers on demand."
                    )
                }
            }
        }
        .navigationTitle(worker.id)
        .navigationBarTitleDisplayMode(.inline)
    }
}
