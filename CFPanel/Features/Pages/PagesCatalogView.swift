import SwiftUI

extension PagesDeploymentHealth {
    var tint: Color {
        switch self {
        case .healthy: .green
        case .inProgress: .blue
        case .failed: .red
        case .unknown: .gray
        }
    }
}

struct PagesCatalogView: View {
    @Environment(PagesViewModel.self) private var pages

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Projects")
                        .font(.headline)
                    Text("This view maps to the account-level Pages list in Cloudflare.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .surfaceCard()

                projectsCard
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Pages")
        .task { await pages.projects.refresh() }
        .refreshable { await pages.projects.refresh(force: true) }
    }

    private var projectsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Pages")
                .font(.headline)

            let projects = pages.projects.items
            if projects.isEmpty {
                if pages.projects.isRefreshing {
                    ProgressView("Loading Pages")
                } else if let message = pages.projects.statusMessage {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else {
                let healthyCount = projects.count(where: \.isHealthy)
                HStack(spacing: 12) {
                    StatPill(title: "Projects", value: projects.count.formatted())
                    StatPill(title: "Healthy", value: healthyCount.formatted())
                    StatPill(title: "Attention", value: (projects.count - healthyCount).formatted())
                }

                LazyVStack(spacing: 16) {
                    ForEach(projects) { project in
                        NavigationLink(value: AccountRoute.pagesProject(id: project.id, .detail)) {
                            PagesProjectRow(project: project)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .surfaceCard()
    }
}

private struct PagesProjectRow: View {
    let project: PagesProject

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(project.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(project.latestStatusText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                StatusBadge(title: project.badgeText, tint: project.canonicalDeployment?.health.tint ?? .orange)
            }

            if let date = project.lastDeploymentDate {
                Text("Updated \(date.formatted(.relative(presentation: .named)))")
                    .footnoteStyle()
                    .lineLimit(1)
            }

            if let subdomain = project.subdomain {
                Text(subdomain)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .insetCard()
    }
}
