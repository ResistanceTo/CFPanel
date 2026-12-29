import SwiftUI

struct DashboardView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var path: [DashboardRoute] = []
    @State private var selectedRoute: DashboardRoute? = .overview

    var body: some View {
        if horizontalSizeClass == .regular {
            regularLayout
        } else {
            compactLayout
        }
    }

    private var compactLayout: some View {
        NavigationStack(path: $path) {
            DashboardOverviewView { path.append($0) }
                .navigationDestination(for: DashboardRoute.self, destination: destination)
        }
    }

    private var regularLayout: some View {
        NavigationSplitView {
            List(selection: $selectedRoute) {
                Section("Monitor Tools") {
                    ForEach(DashboardRoute.allCases) { route in
                        NavigationLink(value: route) {
                            CompactNavigationRow(
                                title: route.title,
                                subtitle: route.subtitle,
                                systemImage: route.systemImage
                            )
                        }
                    }
                }
            }
            .navigationTitle("Monitor")
            .navigationSplitViewColumnWidth(min: 320, ideal: 360)
        } detail: {
            NavigationStack {
                if let selectedRoute {
                    destination(for: selectedRoute)
                } else {
                    ContentUnavailableView(
                        "Select a Monitor Tool",
                        systemImage: "waveform.path.ecg",
                        description: Text("Choose an analytics or incident workflow from the sidebar.")
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func destination(for route: DashboardRoute) -> some View {
        switch route {
        case .overview: DashboardOverviewView { selectedRoute = $0 }
        case .analytics: TrafficAnalyticsView()
        case .performance: TrafficPerformanceView()
        case .activity: AuditLogView()
        case .incidentResponse: IncidentResponseView()
        }
    }
}

/// Loads the traffic a Monitor screen shows, for the active site and the range shared by all of them.
private struct TrafficLoadingModifier: ViewModifier {
    @Environment(Workspace.self) private var workspace
    @Environment(DashboardViewModel.self) private var dashboard
    let range: DashboardTimeRange

    private struct LoadID: Equatable {
        let zoneID: String?
        let range: DashboardTimeRange
    }

    func body(content: Content) -> some View {
        content
            .task(id: LoadID(zoneID: workspace.selectedZoneID, range: range)) {
                await dashboard.loadTraffic(range)
            }
            .refreshable {
                await dashboard.loadTraffic(range, force: true)
            }
    }
}

extension View {
    func loadsTraffic(for range: DashboardTimeRange) -> some View {
        modifier(TrafficLoadingModifier(range: range))
    }
}
