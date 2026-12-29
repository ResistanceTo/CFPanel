import SwiftUI

struct SecurityView: View {
    @Environment(Workspace.self) private var workspace
    @State private var path: [SecurityRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                postureSection
                incidentSection
            }
            .navigationTitle("Security")
            .navigationDestination(for: SecurityRoute.self) { route in
                switch route {
                case .overview:
                    SecurityOverviewView()
                case .rules:
                    RulesCenterView()
                case .incidentResponse:
                    IncidentResponseView()
                }
            }
        }
    }

    private var postureSection: some View {
        Section {
            if let zone = workspace.selectedZone {
                LabeledContent("Protected Site", value: zone.name)
            }

            Text("Use this section to review security posture and manage the standing policies that shape traffic handling.")
                .footnoteStyle()

            NavigationLink(value: SecurityRoute.overview) {
                CompactNavigationRow(
                    title: "Overview",
                    subtitle: "Load the active site's protection state and the quickest operational controls.",
                    systemImage: "shield"
                )
            }

            NavigationLink(value: SecurityRoute.rules) {
                CompactNavigationRow(
                    title: "Rules & Policies",
                    subtitle: "WAF, rate limiting, redirects, cache behavior, and other edge policies.",
                    systemImage: "line.3.horizontal.decrease.circle"
                )
            }
        } header: {
            Text("Posture & Policies")
        } footer: {
            Text("Site selection is managed in Sites. Connection and token details are managed in Settings.")
        }
    }

    private var incidentSection: some View {
        Section {
            Text("Use this section during active incidents when you need immediate mitigation or cache purge tools.")
                .footnoteStyle()

            NavigationLink(value: SecurityRoute.incidentResponse) {
                CompactNavigationRow(
                    title: "Incident Response",
                    subtitle: "Cache purge tools and emergency actions for the active site.",
                    systemImage: "bolt.shield"
                )
            }
        } header: {
            Text("Emergency Actions")
        }
    }
}

private enum SecurityRoute: Hashable {
    case overview
    case rules
    case incidentResponse
}

private struct SecurityOverviewView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(SecurityViewModel.self) private var security

    var body: some View {
        Form {
            MessageSection(message: security.loadFailure)

            Section("Overview") {
                switch security.isUnderAttackModeEnabled {
                case true?:
                    Text("Under Attack Mode is active for the current site. Cloudflare will apply a more aggressive protection posture until you turn it off.")
                        .foregroundStyle(.secondary)
                case false?:
                    Text("The current site is running at its normal protection level.")
                        .foregroundStyle(.secondary)
                case nil:
                    EmptyView()
                }

                if let zone = workspace.selectedZone {
                    LabeledContent("Applies To", value: zone.name)
                }

                UnderAttackModeControl()

                Text("Use this for active incidents or obvious malicious traffic. This is reversible, but it affects live visitor experience immediately.")
                    .footnoteStyle()
            }
        }
        .navigationTitle("Security Overview")
        .task(id: workspace.selectedZoneID) { await security.loadSecurityLevel() }
        .refreshable { await security.loadSecurityLevel(force: true) }
    }
}
