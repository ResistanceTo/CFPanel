import SwiftUI

struct DashboardOverviewView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(DashboardViewModel.self) private var dashboard
    @AppStorage("dashboard_range") private var range = DashboardTimeRange.last24Hours

    let openRoute: (DashboardRoute) -> Void

    private var snapshot: DashboardSnapshot? {
        dashboard.snapshot(for: range)
    }

    var body: some View {
        List {
            statusSection
            MessageSection(message: dashboard.loadFailure(for: range))
            metricsSection
            quickActionsSection
            healthSection
        }
        .navigationTitle("Monitor")
        .loadsTraffic(for: range)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Refresh") {
                    Task { await dashboard.loadTraffic(range, force: true) }
                }
                .disabled(dashboard.isRefreshing || workspace.selectedZoneID == nil)
            }
        }
    }

    private var statusSection: some View {
        Section {
            LabeledContent("Active Site", value: workspace.selectedZone?.name ?? "No site selected")
            LabeledContent("Workspace Status", value: statusTitle)
            LabeledContent("Monitor Window", value: range.title)
            if let lastRefreshAt = workspace.lastRefreshAt {
                LabeledContent("Last Refresh", value: lastRefreshAt.shortDateTime)
            }
        } header: {
            Text("Operational Overview")
        } footer: {
            Text(workspace.selectedZone == nil
                ? "Sites owns active site selection. Once a site is selected, Monitor surfaces traffic, performance, and incident tooling here."
                : "Your active site is ready. Review live health, open analytics, or jump into incident response.")
        }
    }

    private var metricsSection: some View {
        Section {
            metricRow("Requests", value: snapshot?.totalRequests.compactAbbreviated ?? "n/a", systemImage: "bolt.horizontal.circle")
            metricRow("Bandwidth", value: snapshot?.totalBandwidth.bytesFormatted ?? "n/a", systemImage: "arrow.up.arrow.down.circle")
            metricRow("Visitors", value: snapshot?.insights?.uniques.compactAbbreviated ?? "n/a", systemImage: "person.3")
            metricRow(
                "Threats",
                value: snapshot?.insights?.threats.compactAbbreviated ?? "n/a",
                systemImage: "shield.lefthalf.filled"
            )
        } header: {
            Text("Overview")
        } footer: {
            Text("Use these headline metrics for a fast check, then open a workflow below when you need more detail.")
        }
    }

    private var quickActionsSection: some View {
        Section {
            ForEach([DashboardRoute.analytics, .performance, .incidentResponse, .activity]) { route in
                Button {
                    openRoute(route)
                } label: {
                    HStack(spacing: 12) {
                        CompactNavigationRow(
                            title: route.title,
                            subtitle: route.subtitle,
                            systemImage: route.systemImage
                        )
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text("Quick Actions")
        } footer: {
            Text("Jump straight into the workflows you are most likely to need when checking a site.")
        }
    }

    private var healthSection: some View {
        Section {
            Text(trafficSummary)
                .footnoteStyle()

            if let health = snapshot?.health {
                metricRow(
                    "Error Rate",
                    value: health.errorRate.formatted(.percent.precision(.fractionLength(1))),
                    systemImage: "waveform.badge.exclamationmark"
                )
                metricRow(
                    "2xx Responses",
                    value: health.successfulRequests.compactAbbreviated,
                    systemImage: "checkmark.circle"
                )
                metricRow(
                    "5xx Responses",
                    value: health.serverErrorRequests.compactAbbreviated,
                    systemImage: "xmark.octagon"
                )
            } else {
                Text("Detailed request health becomes available after analytics load for the active site.")
                    .footnoteStyle()
            }
        } header: {
            Text("Traffic Snapshot")
        } footer: {
            Text("Traffic Snapshot works best as a compact health readout before you drill into Traffic Analytics.")
        }
    }

    private func metricRow(_ title: LocalizedStringResource, value: String, systemImage: String) -> some View {
        LabeledContent {
            Text(value)
                .fontWeight(.semibold)
                .contentTransition(.numericText())
        } label: {
            Label(title, systemImage: systemImage)
        }
    }

    private var trafficSummary: String {
        guard let snapshot, snapshot.totalRequests > 0 else {
            return "No traffic has been loaded yet for the selected window. Pull to refresh or open Traffic Analytics for a deeper look."
        }
        return "\(snapshot.totalRequests.compactAbbreviated) requests and \(snapshot.totalBandwidth.bytesFormatted) transferred in the \(range.title.lowercased()) window."
    }

    private var statusTitle: String {
        if workspace.selectedZone == nil {
            return "Waiting for site selection"
        }
        return dashboard.isRefreshing ? "Refreshing monitor data" : "Ready"
    }
}
