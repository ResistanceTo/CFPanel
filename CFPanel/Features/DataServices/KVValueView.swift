import SwiftUI

struct KVValueView: View {
    @Environment(DataServicesViewModel.self) private var services
    @Environment(\.dismiss) private var dismiss
    @AppStorage(DangerousOperationsSettings.advancedModeStorageKey) private var isDangerousModeEnabled = false

    let namespace: KVNamespace
    let key: KVKey
    let onChange: () -> Void

    @State private var loader = ScreenLoader<KVValueSnapshot>()
    @State private var action = ScreenAction()
    @State private var isConfirmingDeletion = false
    @State private var editorDraft: KVKeyDraft?

    private var expiration: Date? {
        loader.value?.expiration ?? key.expirationDate
    }

    var body: some View {
        List {
            keySection
            valueSection

            if let metadata = loader.value?.metadata {
                Section("Metadata") {
                    CodeText(text: metadata.prettyPrintedString)
                }
            }

            Section("Actions") {
                Button("Edit Value") {
                    if let snapshot = loader.value {
                        editorDraft = KVKeyDraft(key: key.name, snapshot: snapshot, expiration: expiration)
                    }
                }
                .disabled(loader.value?.isEditable != true || loader.isLoading)

                if isDangerousModeEnabled {
                    Button("Delete Key", role: .destructive) {
                        isConfirmingDeletion = true
                    }
                }
            }
            .disabled(action.isRunning)

            MessageSection(message: action.message)
        }
        .navigationTitle(key.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .countdownConfirmationDialog(
            "Delete this KV key?",
            isPresented: $isConfirmingDeletion,
            message: DangerousOperationMessage.destructive(
                resource: "KV key",
                name: key.name,
                scope: namespace.title,
                impact: "Cloudflare will remove this key and its value from the namespace. Reads for this key can start failing immediately."
            ),
            actionTitle: "Delete Key"
        ) {
            Task { await delete() }
        }
        .sheet(item: $editorDraft) { draft in
            KVKeyEditorView(namespace: namespace, draft: draft) {
                Task { await load() }
                onChange()
            }
        }
    }

    private var keySection: some View {
        Section("Key") {
            LabeledContent("Namespace", value: namespace.title)
            LabeledContent("Key", value: key.name)
            if let snapshot = loader.value {
                LabeledContent("Size", value: "\(snapshot.byteCount) bytes")
                if let contentType = snapshot.contentType {
                    LabeledContent("Content Type", value: contentType)
                }
            }
            if let expiration {
                LabeledContent("Expires", value: expiration.shortDateTime)
            }
        }
    }

    private var valueSection: some View {
        Section("Value") {
            if let snapshot = loader.value {
                LabeledContent("Preview", value: snapshot.previewTitle)
                CodeText(text: snapshot.value)
                if snapshot.isTruncated {
                    Text("The value is larger than the in-app preview limit, so it cannot be edited here.")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            } else if loader.isLoading {
                ProgressView("Loading Value")
            }
            if let errorMessage = loader.errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func load() async {
        await loader.load { try await services.loadValue(of: key.name, in: namespace) }
    }

    private func delete() async {
        await action.run {
            try await services.delete(key: key.name, in: namespace)
            onChange()
            dismiss()
            return nil
        }
    }
}
