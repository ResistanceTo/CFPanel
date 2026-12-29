import SwiftUI

struct DNSScanReviewView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(DNSViewModel.self) private var dns

    @State private var loader = ScreenLoader<[DNSRecord]>()
    @State private var action = ScreenAction()
    @State private var rawJSON: RawJSONPayload?

    var body: some View {
        List {
            discoverySection
            pendingRecordsSection
        }
        .navigationTitle("DNS Discovery")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: workspace.selectedZoneID) { loader.reset() }
        .task(id: workspace.selectedZoneID) { await load() }
        .refreshable { await load() }
        .sheet(item: $rawJSON) { payload in
            RawJSONView(payload: payload)
        }
    }

    private var discoverySection: some View {
        Section("Discovery") {
            Text("Use Cloudflare DNS scan review to inspect discovered records before adding them to the zone.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button("Start New Scan") {
                run {
                    try await dns.startScan()
                    return "Scan started. Refresh review queue in a moment."
                }
            }
            .disabled(action.isRunning || workspace.selectedZoneID == nil)

            Button("Refresh Review Queue") {
                Task { await load() }
            }
            .disabled(loader.isLoading || workspace.selectedZoneID == nil)

            if let message = action.message {
                Label(message, systemImage: "clock.arrow.circlepath")
                    .foregroundStyle(.blue)
            }
            FailureLabel(message: loader.errorMessage)
        }
    }

    private var pendingRecordsSection: some View {
        Section("Pending Records") {
            if loader.isLoadingInitially {
                ProgressView("Loading Review Queue")
            } else if let records = loader.value, records.isEmpty == false {
                ForEach(records) { record in
                    row(for: record)
                }
            } else {
                Text("No discovered DNS records are waiting for review.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func row(for record: DNSRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                DNSRecordTypeLabel(type: record.type)

                VStack(alignment: .leading, spacing: 6) {
                    Text(record.name)
                        .font(.subheadline.weight(.semibold))
                    Text(record.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }

            if record.attentionReasons.isEmpty == false {
                Text(record.attentionReasons.joined(separator: "  ·  "))
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            HStack(spacing: 12) {
                Button("Accept") {
                    run {
                        try await dns.accept(record)
                        return "Record accepted."
                    }
                }
                .buttonStyle(.borderedProminent)

                Button("Reject", role: .destructive) {
                    run {
                        try await dns.reject(record)
                        return "Record rejected."
                    }
                }
                .buttonStyle(.bordered)

                Button("Raw JSON") {
                    rawJSON = RawJSONPayload(title: record.name, json: record.rawValue)
                }
                .buttonStyle(.borderless)
            }
            .disabled(action.isRunning)
        }
        .padding(.vertical, 6)
    }

    private func load() async {
        await loader.load { try await dns.loadScannedRecords() }
    }

    private func run(_ operation: @escaping () async throws -> String) {
        Task {
            await action.run(operation)
            await load()
        }
    }
}
