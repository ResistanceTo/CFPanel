import Foundation
import Observation

@Observable
final class DNSViewModel: WorkspaceScoped {
    private enum Resource {
        case records
    }

    private(set) var records: [DNSRecord] = []
    /// `records` that match `filter`. Stored, because zones can have thousands of records and views read
    /// this on every update.
    private(set) var filteredRecords: [DNSRecord] = []
    private(set) var riskSummary = DNSRiskSummary()
    var filter = DNSRecordFilter() {
        didSet {
            if filter != oldValue {
                filteredRecords = records.filter(filter.matches)
            }
        }
    }
    var editor: DNSRecordDraft?

    @ObservationIgnored private let workspace: Workspace
    private let loader = ResourceLoader<Resource>()

    init(workspace: Workspace) {
        self.workspace = workspace
        workspace.register(self)
    }

    var isRefreshing: Bool {
        loader.isActive
    }

    /// Why the latest load failed. `records` may then be empty or out of date.
    var loadFailure: String? { loader.failures[.records] }

    /// Nothing is known about the zone's records, which is not the same as a zone without records.
    var isUnavailable: Bool {
        records.isEmpty && loadFailure != nil
    }

    func resetZoneState() {
        loader.reset()
        setRecords([])
        filter = DNSRecordFilter()
        editor = nil
    }

    // MARK: - Records

    func loadRecords(force: Bool = false) async {
        await workspace.performLoad { try await refreshRecords(force: force) }
    }

    /// Saves the record and closes the editor. Failures belong in the editor: an alert from the app shell
    /// would replace the sheet and discard what the user typed.
    func save(_ draft: DNSRecordDraft) async throws {
        try await workspace.changeZone { api, zoneID in
            if let recordID = draft.recordID {
                try await api.updateDNSRecord(zoneID: zoneID, recordID: recordID, draft: draft)
            } else {
                try await api.createDNSRecord(zoneID: zoneID, draft: draft)
            }
        } apply: { _ in
            editor = nil
        }
        workspace.notify(draft.recordID == nil ? "DNS record created." : "DNS record updated.")
        await loadRecords(force: true)
    }

    func delete(_ record: DNSRecord) async {
        await workspace.perform {
            try await DangerousActionAuthorizer.authorize(reason: "Confirm deletion of DNS record \(record.name).")
            try await workspace.changeZone { api, zoneID in
                try await api.deleteDNSRecord(zoneID: zoneID, recordID: record.id)
            } apply: {
                setRecords(records.filter { $0.id != record.id })
            }
            workspace.notify("DNS record deleted.")
        }
    }

    private func refreshRecords(force: Bool) async throws {
        try await workspace.loadZoneResource(.records, with: loader, force: force) { api, zoneID in
            try await api.listDNSRecords(zoneID: zoneID)
        } apply: { [self] records in
            setRecords(records)
        }
    }

    private func setRecords(_ records: [DNSRecord]) {
        self.records = records
        filteredRecords = records.filter(filter.matches)
        riskSummary = DNSRiskSummary(records: records)
    }

    // MARK: - Discovery

    func startScan() async throws {
        try await workspace.api.triggerDNSScan(zoneID: workspace.requireZoneID())
    }

    func loadScannedRecords() async throws -> [DNSRecord] {
        try await workspace.api.listScannedDNSRecords(zoneID: workspace.requireZoneID())
    }

    func accept(_ record: DNSRecord) async throws {
        try await workspace.api.reviewScannedDNSRecords(
            zoneID: workspace.requireZoneID(),
            accepts: [record.scanReviewPayload],
            rejects: []
        )
        await loadRecords(force: true)
    }

    func reject(_ record: DNSRecord) async throws {
        try await workspace.api.reviewScannedDNSRecords(
            zoneID: workspace.requireZoneID(),
            accepts: [],
            rejects: [record.id]
        )
    }

    // MARK: - Zone file

    func exportZoneFile() async throws -> String {
        try await workspace.api.exportDNSRecords(zoneID: workspace.requireZoneID())
    }

    func importZoneFile(name: String, data: Data, proxied: Bool) async throws -> DNSImportResult {
        let result = try await workspace.api.importDNSRecords(
            zoneID: workspace.requireZoneID(),
            fileName: name,
            fileData: data,
            proxied: proxied
        )
        await loadRecords(force: true)
        return result
    }
}
