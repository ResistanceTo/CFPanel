import SwiftUI

struct DNSRecordDetailView: View {
    @Environment(DNSViewModel.self) private var dns
    @Environment(\.dismiss) private var dismiss

    let record: DNSRecord
    let showRawJSON: () -> Void
    let edit: () -> Void

    @State private var copiedMessage: String?

    var body: some View {
        NavigationStack {
            List {
                recordSection

                if let comment = record.comment?.nonEmpty {
                    Section("Comment") {
                        Text(comment)
                            .font(.subheadline)
                    }
                }

                if record.attentionReasons.isEmpty == false {
                    Section("Attention") {
                        ForEach(record.attentionReasons, id: \.self) { reason in
                            Label(reason, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        }
                    }
                }

                quickActionsSection

                Section("More") {
                    if record.supportedType != nil {
                        Button("Edit Record") {
                            dismiss()
                            edit()
                        }
                    }
                    Button("View Raw JSON") {
                        dismiss()
                        showRawJSON()
                    }
                }

                if let copiedMessage {
                    Section {
                        Label(copiedMessage, systemImage: "checkmark.circle")
                            .foregroundStyle(.green)
                    }
                }
            }
            .navigationTitle(record.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var recordSection: some View {
        Section("Record") {
            LabeledContent("Name", value: record.name)
            LabeledContent("Type", value: record.type)
            LabeledContent("Value", value: record.summary)
            LabeledContent("TTL", value: TTLSelection.title(for: record.ttl))
            if let priority = record.priority {
                LabeledContent("Priority", value: priority.formatted())
            }
            LabeledContent("Exposure", value: record.proxyStatusTitle)
            if let modifiedOn = record.modifiedOn {
                LabeledContent("Updated", value: modifiedOn.shortDateTime)
            }
        }
    }

    private var quickActionsSection: some View {
        Section("Quick Actions") {
            Button("Copy Record Name") {
                copy(record.name, message: "Record name copied.")
            }
            Button("Copy Record Value") {
                copy(record.summary, message: "Record value copied.")
            }
            Button("Filter Same Name") {
                dns.filter.searchText = record.name
                dismiss()
            }
            Button("Filter Same Type") {
                dns.filter.type = DNSRecordTypeFilter(selecting: record)
                dismiss()
            }
            Button("Show Attention Only") {
                dns.filter.scope = .attentionOnly
                dismiss()
            }
        }
    }

    private func copy(_ value: String, message: String) {
        UIPasteboard.general.string = value
        copiedMessage = message
    }
}
