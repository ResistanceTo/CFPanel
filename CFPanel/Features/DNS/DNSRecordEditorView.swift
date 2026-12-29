import SwiftUI

struct DNSRecordEditorView: View {
    @Environment(DNSViewModel.self) private var dns
    @Environment(\.dismiss) private var dismiss
    @State private var draft: DNSRecordDraft
    @State private var action = ScreenAction()

    init(draft: DNSRecordDraft) {
        _draft = State(initialValue: draft)
    }

    private var isNew: Bool {
        draft.recordID == nil
    }

    var body: some View {
        NavigationStack {
            Form {
                typeSection

                TextField("Name", text: $draft.name)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                valueSection

                Picker("TTL", selection: $draft.ttl) {
                    ForEach(TTLSelection.options(including: draft.ttl), id: \.self) { ttl in
                        Text(TTLSelection.title(for: ttl)).tag(ttl)
                    }
                }

                if draft.type.supportsProxied {
                    Toggle("Proxied", isOn: $draft.proxied)
                }

                if draft.type.supportsPriority {
                    LabeledContent("Priority") {
                        TextField(
                            "Priority",
                            value: Binding(get: { draft.priority ?? 10 }, set: { draft.priority = $0 }),
                            format: .number.grouping(.never)
                        )
                        .multilineTextAlignment(.trailing)
                        .keyboardType(.numberPad)
                    }
                }

                TextField("Comment", text: $draft.comment)

                if let validationError = draft.validationError {
                    Section {
                        Label(validationError, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                }
                MessageSection("Error", message: action.message)
            }
            .navigationTitle(isNew ? "New DNS Record" : "Edit DNS Record")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            await action.run {
                                try await dns.save(draft)
                                return nil
                            }
                        }
                    }
                    .disabled(draft.validationError != nil || action.isRunning)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(action.isRunning)
    }

    @ViewBuilder
    private var typeSection: some View {
        if isNew {
            Picker("Type", selection: $draft.type) {
                ForEach(SupportedDNSRecordType.allCases) { type in
                    Text(type.title).tag(type)
                }
            }
        } else {
            // Cloudflare no longer accepts type changes on existing records (since 2026-06-30).
            LabeledContent("Type") {
                Text(draft.type.title)
            }
            Text("To change the type, delete this record and create a new one.")
                .footnoteStyle()
        }
    }

    @ViewBuilder
    private var valueSection: some View {
        if draft.type.usesStructuredData {
            Section("Record Data") {
                Text(draft.type.guidance)
                    .footnoteStyle()

                ForEach(draft.type.dataFields) { field in
                    LabeledContent {
                        TextField(
                            field.placeholder,
                            text: Binding(
                                get: { draft.data[field.key] ?? "" },
                                set: { draft.data[field.key] = $0 }
                            )
                        )
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(field.valueKind == .integer ? .numberPad : .default)
                    } label: {
                        Text(field.title)
                    }
                }
            }
        } else {
            TextField(draft.type.contentTitle, text: $draft.content, axis: .vertical)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .lineLimit(3 ... 6)
            Text(draft.type.guidance)
                .footnoteStyle()
        }
    }
}
