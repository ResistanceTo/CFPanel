import SwiftUI

struct AuditLogView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(DashboardViewModel.self) private var dashboard
    @AppStorage("dashboard_activity_range") private var range = AuditLogTimeRange.last7Days
    @AppStorage("dashboard_activity_scope") private var preferredScope = AuditLogScope.currentZone
    @State private var loader = ScreenLoader<[AuditLogEntry]>()

    private struct LoadID: Equatable {
        let zoneID: String?
        let range: AuditLogTimeRange
        let scope: AuditLogScope
    }

    private var scope: AuditLogScope {
        workspace.selectedZoneID == nil ? .account : preferredScope
    }

    private var loadID: LoadID {
        LoadID(zoneID: workspace.selectedZoneID, range: range, scope: scope)
    }

    var body: some View {
        List {
            filtersSection
            summarySection
            entriesSection
        }
        .navigationTitle("Audit Log")
        .navigationBarTitleDisplayMode(.inline)
        // Entries of the previous filters must not appear under the new ones. Coming back from an entry also
        // restarts the task, and must not clear the list.
        .onChange(of: loadID) { loader.reset() }
        .task(id: loadID) { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        await loader.load { try await dashboard.loadAuditLog(range: range, scope: scope) }
    }

    private var filtersSection: some View {
        Section("Filters") {
            Picker("Range", selection: $range) {
                ForEach(AuditLogTimeRange.allCases) { range in
                    Text(range.title).tag(range)
                }
            }
            .pickerStyle(.segmented)

            if workspace.selectedZoneID != nil {
                Picker("Scope", selection: $preferredScope) {
                    ForEach(AuditLogScope.allCases) { scope in
                        Text(scope.title).tag(scope)
                    }
                }
                .pickerStyle(.segmented)
            } else {
                LabeledContent("Scope", value: "Account")
            }
        }
    }

    private var summarySection: some View {
        Section("Summary") {
            if let accountID = workspace.accountID {
                IdentifierRow("Account", value: accountID)
            }
            if scope == .currentZone, let zone = workspace.selectedZone {
                LabeledContent("Zone", value: zone.name)
            }
            if let entries = loader.value {
                LabeledContent("Returned", value: entries.count.formatted())
            }
            Text("This page loads account activity only when you open it. Tap a row for full details without making another list request.")
                .footnoteStyle()
        }
    }

    private var entriesSection: some View {
        Section("Audit Logs") {
            if loader.isLoadingInitially {
                ProgressView("Loading Audit Log")
            } else if let errorMessage = loader.errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.secondary)
            } else if let entries = loader.value, entries.isEmpty == false {
                ForEach(entries) { entry in
                    NavigationLink {
                        AuditLogEntryView(entry: entry)
                    } label: {
                        AuditLogEntryRow(entry: entry)
                    }
                }
            } else {
                Text("No activity entries were returned for the selected filters.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct AuditLogEntryRow: View {
    let entry: AuditLogEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.actionTitle)
                        .font(.subheadline.weight(.semibold))
                    Text(entry.resourceTitle)
                        .footnoteStyle()
                }
                .lineLimit(2)

                Spacer(minLength: 0)

                StatusBadge(title: entry.resultTitle, tint: entry.resultTint)
            }

            Group {
                Text(entry.actorTitle)
                HStack(spacing: 12) {
                    if let interfaceTitle = entry.interfaceTitle {
                        Text(interfaceTitle)
                    }
                    if let time = entry.action?.time {
                        Text(time.shortDateTime)
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .padding(.vertical, 4)
    }
}

private struct AuditLogEntryView: View {
    let entry: AuditLogEntry

    var body: some View {
        List {
            Section("Action") {
                LabeledContent("Type", value: entry.action?.type?.humanized ?? entry.actionTitle)
                LabeledContent("Result", value: entry.resultTitle)
                if let time = entry.action?.time {
                    LabeledContent("When", value: time.shortDateTime)
                }
                if let interfaceTitle = entry.interfaceTitle {
                    LabeledContent("Interface", value: interfaceTitle)
                }
            }

            Section("Actor") {
                LabeledContent("Actor", value: entry.actorTitle)
                if let ipAddress = entry.actor?.ipAddress?.nonEmpty {
                    LabeledContent("IP", value: ipAddress)
                }
                if let actorID = entry.actor?.id?.nonEmpty {
                    IdentifierRow("Actor ID", value: actorID)
                }
            }

            Section("Resource") {
                LabeledContent("Resource", value: entry.resourceTitle)
                if let resourceID = entry.resource?.id?.nonEmpty {
                    IdentifierRow("Resource ID", value: resourceID)
                }
                if let zoneName = entry.zone?.name?.nonEmpty {
                    LabeledContent("Zone", value: zoneName)
                }
                if let zoneID = entry.zone?.id?.nonEmpty {
                    IdentifierRow("Zone ID", value: zoneID)
                }
            }

            if let raw = entry.raw {
                Section("Metadata") {
                    CodeText(text: raw.prettyPrintedString)
                }
            }
        }
        .navigationTitle(entry.actionTitle)
        .navigationBarTitleDisplayMode(.inline)
    }
}
