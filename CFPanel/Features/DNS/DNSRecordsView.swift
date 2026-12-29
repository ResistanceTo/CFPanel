import SwiftUI

struct DNSRecordsView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(DNSViewModel.self) private var dns
    @AppStorage(DangerousOperationsSettings.advancedModeStorageKey) private var isDangerousModeEnabled = false
    @State private var detailRecord: DNSRecord?
    @State private var rawJSON: RawJSONPayload?
    @State private var recordPendingDeletion: DNSRecord?

    var body: some View {
        @Bindable var dns = dns

        List {
            Section {
                ZoneContextCard(recordCount: dns.isUnavailable ? nil : dns.records.count)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            MessageSection(message: dns.loadFailure)

            filtersSection

            if dns.isUnavailable == false {
                Section("Attention") {
                    DNSRiskSummaryCard(summary: dns.riskSummary)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }

            recordsSection
        }
        .navigationTitle("DNS")
        .searchable(text: $dns.filter.searchText, prompt: "Search records")
        .task(id: workspace.selectedZoneID) { await dns.loadRecords() }
        .refreshable { await dns.loadRecords(force: true) }
        .toolbar { toolbarContent }
        .sheet(item: $dns.editor) { draft in
            DNSRecordEditorView(draft: draft)
        }
        .sheet(item: $detailRecord) { record in
            DNSRecordDetailView(
                record: record,
                showRawJSON: { showRawJSON(of: record) },
                edit: { dns.editor = DNSRecordDraft(record: record) }
            )
        }
        .sheet(item: $rawJSON) { payload in
            RawJSONView(payload: payload)
        }
        .countdownConfirmationDialog(
            "Delete this DNS record?",
            presenting: $recordPendingDeletion,
            message: { record in
                DangerousOperationMessage.destructive(
                    resource: "DNS record",
                    name: "\(record.type) \(record.name)",
                    scope: workspace.selectedZone?.name,
                    impact: "Cloudflare will stop serving this record. Traffic, mail, or verification flows using \(record.summary) can break immediately."
                )
            },
            actionTitle: "Delete Record"
        ) { record in
            Task { await dns.delete(record) }
        }
    }

    private var filtersSection: some View {
        @Bindable var dns = dns

        return Section("Filters") {
            Picker("Type", selection: $dns.filter.type) {
                ForEach(DNSRecordTypeFilter.allCases) { Text($0.title).tag($0) }
            }
            Picker("Exposure", selection: $dns.filter.exposure) {
                ForEach(DNSProxyFilter.allCases) { Text($0.title).tag($0) }
            }
            Picker("Scope", selection: $dns.filter.scope) {
                ForEach(DNSRiskFilter.allCases) { Text($0.title).tag($0) }
            }
        }
    }

    private var recordsSection: some View {
        Section {
            if dns.filteredRecords.isEmpty {
                if dns.isRefreshing {
                    ProgressView("Loading DNS")
                        .frame(maxWidth: .infinity)
                } else if dns.isUnavailable == false {
                    ContentUnavailableView(
                        "No DNS Records",
                        systemImage: "network",
                        description: Text("The selected zone has no records matching your filter.")
                    )
                }
            }

            ForEach(dns.filteredRecords) { record in
                Button {
                    detailRecord = record
                } label: {
                    DNSRecordRow(record: record)
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    if isDangerousModeEnabled, record.supportedType != nil {
                        Button("Delete", role: .destructive) {
                            recordPendingDeletion = record
                        }
                    }
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu {
                NavigationLink {
                    DNSScanReviewView()
                } label: {
                    Label("DNS Discovery", systemImage: "magnifyingglass.circle")
                }
                NavigationLink {
                    DNSZoneFileView()
                } label: {
                    Label("Zone File", systemImage: "doc.text")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel("More DNS actions")
            .disabled(workspace.selectedZoneID == nil)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                dns.editor = DNSRecordDraft()
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel("Add DNS record")
            .disabled(workspace.selectedZoneID == nil)
        }
    }

    private func showRawJSON(of record: DNSRecord) {
        rawJSON = RawJSONPayload(title: record.name, json: record.rawValue)
    }
}

private struct DNSRecordRow: View {
    let record: DNSRecord

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            DNSRecordTypeLabel(type: record.type)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 8) {
                    Text(record.name)
                    if record.isDNSOnlyWebRecord {
                        badge("DNS Only", tint: .orange)
                    }
                    if record.isWildcard {
                        badge("Wildcard", tint: .blue)
                    }
                }

                Text(record.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let comment = record.comment?.nonEmpty {
                    Text(comment)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if record.supportedType == nil {
                    Text("Raw JSON fallback")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .contentShape(.rect)
    }

    private func badge(_ title: String, tint: Color) -> some View {
        Text(title)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(tint.opacity(0.12), in: .capsule)
    }
}

struct DNSRecordTypeLabel: View {
    let type: String

    var body: some View {
        Text(type)
            .font(.caption.bold())
            .foregroundStyle(.blue)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: 56, alignment: .leading)
    }
}

private struct DNSRiskSummaryCard: View {
    let summary: DNSRiskSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if summary.totalAttentionItems == 0 {
                Label("No DNS records need attention right now.", systemImage: "checkmark.circle")
                    .foregroundStyle(.green)
            } else {
                Text("Review these records before making broader zone changes.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    StatPill(title: "DNS-only Web", value: summary.dnsOnlyWebRecords.formatted(), tint: .orange)
                    StatPill(title: "Wildcard", value: summary.wildcardRecords.formatted(), tint: .blue)
                    StatPill(title: "Unsupported", value: summary.unsupportedRecords.formatted(), tint: .red)
                }
            }
        }
        .surfaceCard()
    }
}
