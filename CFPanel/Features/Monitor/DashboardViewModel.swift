import Foundation
import Observation

@Observable
final class DashboardViewModel: WorkspaceScoped {
    /// Kept per range, so switching back is instant and numbers never appear under another range's label.
    private var snapshots: [DashboardTimeRange: DashboardSnapshot] = [:]

    @ObservationIgnored private let workspace: Workspace
    private let loader = ResourceLoader<DashboardTimeRange>()

    init(workspace: Workspace) {
        self.workspace = workspace
        workspace.register(self)
    }

    var isRefreshing: Bool {
        loader.isActive
    }

    /// Nil until the range is loaded, so that missing data never reads as zero traffic.
    func snapshot(for range: DashboardTimeRange) -> DashboardSnapshot? {
        snapshots[range]
    }

    /// Why the latest load failed. The snapshot may then be missing or out of date.
    func loadFailure(for range: DashboardTimeRange) -> String? {
        loader.failures[range]
    }

    func resetZoneState() {
        loader.reset()
        snapshots = [:]
    }

    func loadTraffic(_ range: DashboardTimeRange, force: Bool = false) async {
        await workspace.performLoad {
            try await workspace.loadZoneResource(range, with: loader, force: force) { api, zoneID in
                try await api.fetchTraffic(zoneID: zoneID, range: range)
            } apply: { [self] in
                snapshots[range] = $0 ?? .empty
            }
        }
    }

    func loadAuditLog(range: AuditLogTimeRange, scope: AuditLogScope) async throws -> [AuditLogEntry] {
        let now = Date()
        return try await workspace.api.listAuditLogs(
            accountID: workspace.requireAccountID(),
            since: range.start(before: now),
            before: now,
            zoneID: scope == .currentZone ? workspace.selectedZoneID : nil
        )
    }
}
