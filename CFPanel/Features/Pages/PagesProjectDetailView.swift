import SwiftUI

struct PagesProjectDetailView: View {
    let project: PagesProject

    var body: some View {
        List {
            Section("Project") {
                LabeledContent("Name", value: project.name)
                if let subdomain = project.subdomain {
                    IdentifierRow("Subdomain", value: subdomain)
                }
                if let productionBranch = project.productionBranch {
                    LabeledContent("Production Branch", value: productionBranch)
                }
            }

            Section("Current Production Status") {
                if let deployment = project.canonicalDeployment {
                    LabeledContent("Status", value: deployment.statusTitle)
                    LabeledContent("Environment", value: deployment.environmentTitle)
                    if let createdOn = deployment.createdOn {
                        LabeledContent("Created", value: createdOn.shortDateTime)
                    }
                    if let modifiedOn = deployment.modifiedOn {
                        LabeledContent("Updated", value: modifiedOn.shortDateTime)
                    }
                } else {
                    Text("The catalog did not return a canonical production deployment for this project.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Project Menus") {
                NavigationLink(value: AccountRoute.pagesProject(id: project.id, .deployments)) {
                    DetailedMenuRow(
                        title: "Deployments",
                        detail: "Load production and preview deployment history, logs, retries, rollbacks, and deletion."
                    )
                }
                NavigationLink(value: AccountRoute.pagesProject(id: project.id, .domains)) {
                    DetailedMenuRow(
                        title: "Custom Domains",
                        detail: "Load attached domains, validation state, and domain-level actions only when you open this page."
                    )
                }
                NavigationLink(value: AccountRoute.pagesProject(id: project.id, .operations)) {
                    DetailedMenuRow(
                        title: "Project Operations",
                        detail: "Purge build cache or delete the project without loading domain inventory."
                    )
                }
            }
        }
        .navigationTitle(project.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
