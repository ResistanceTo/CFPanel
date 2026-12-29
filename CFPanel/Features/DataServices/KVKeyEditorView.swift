import SwiftUI

struct KVKeyEditorView: View {
    @Environment(DataServicesViewModel.self) private var services
    @Environment(\.dismiss) private var dismiss

    let namespace: KVNamespace
    let onSaved: () -> Void

    @State private var draft: KVKeyDraft
    @State private var action = ScreenAction()

    init(namespace: KVNamespace, draft: KVKeyDraft, onSaved: @escaping () -> Void) {
        self.namespace = namespace
        self.onSaved = onSaved
        _draft = State(initialValue: draft)
    }

    private var isNew: Bool {
        draft.existingKey == nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Namespace") {
                    LabeledContent("Namespace", value: namespace.title)
                }

                Section("Key") {
                    if let existingKey = draft.existingKey {
                        LabeledContent("Key", value: existingKey)
                    } else {
                        TextField("session:token", text: $draft.key)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(.body, design: .monospaced))
                    }
                }

                Section("Value") {
                    codeEditor(text: $draft.value, minHeight: 220)
                }

                Section("Metadata") {
                    codeEditor(text: $draft.metadataText, minHeight: 120)
                }

                expirationSection
                MessageSection(message: action.message)
            }
            .navigationTitle(isNew ? "New Key" : "Edit Key")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? "Create" : "Save") {
                        Task { await save() }
                    }
                    .disabled(action.isRunning || (isNew && draft.key.trimmed.isEmpty))
                }
            }
        }
        .interactiveDismissDisabled(action.isRunning)
    }

    private var expirationSection: some View {
        Section("Expiration") {
            Picker("Mode", selection: $draft.expirationMode) {
                ForEach(KVKeyDraft.ExpirationMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            switch draft.expirationMode {
            case .none:
                EmptyView()
            case .absolute:
                DatePicker("Expires At", selection: $draft.expirationDate, in: Date()...)
            case .ttl:
                TextField("3600", text: $draft.ttlText)
                    .keyboardType(.numberPad)
                    .font(.system(.body, design: .monospaced))
            }
        }
    }

    private func codeEditor(text: Binding<String>, minHeight: CGFloat) -> some View {
        TextEditor(text: text)
            .font(.system(.body, design: .monospaced))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .frame(minHeight: minHeight)
    }

    private func save() async {
        await action.run {
            try await services.save(draft.validated(), in: namespace)
            onSaved()
            dismiss()
            return nil
        }
    }
}
