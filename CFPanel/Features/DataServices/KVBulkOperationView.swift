import SwiftUI

struct KVBulkOperationView: View {
    @Environment(DataServicesViewModel.self) private var services
    @Environment(\.dismiss) private var dismiss
    @AppStorage(DangerousOperationsSettings.advancedModeStorageKey) private var isDangerousModeEnabled = false

    let namespace: KVNamespace
    let mode: KVBulkMode
    let onCompleted: () -> Void

    @State private var payload = ""
    @State private var action = ScreenAction()
    @State private var isConfirmingDeletion = false

    private var isAllowed: Bool {
        mode == .write || isDangerousModeEnabled
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Namespace") {
                    LabeledContent("Namespace", value: namespace.title)
                }

                Section(mode == .write ? "Bulk Write JSON" : "Keys") {
                    TextEditor(text: $payload)
                        .font(.system(.body, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .frame(minHeight: 260)

                    Text(mode.helpText)
                        .footnoteStyle()

                    if isAllowed == false {
                        Text("Enable Advanced Dangerous Mode in Settings before bulk deleting keys.")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }

                MessageSection(message: action.message)
            }
            .navigationTitle(mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(mode.actionTitle) {
                        switch mode {
                        case .write: Task { await write() }
                        case .delete: isConfirmingDeletion = true
                        }
                    }
                    .disabled(action.isRunning || payload.trimmed.isEmpty || isAllowed == false)
                }
            }
        }
        .interactiveDismissDisabled(action.isRunning)
        .countdownConfirmationDialog(
            "Bulk delete KV keys?",
            isPresented: $isConfirmingDeletion,
            message: DangerousOperationMessage.destructive(
                resource: "KV keys",
                name: "\(payload.trimmedLines.count) keys",
                scope: namespace.title,
                impact: "Cloudflare will remove every listed key from the namespace. Reads for those keys can start failing immediately."
            ),
            actionTitle: "Delete Keys"
        ) {
            Task { await delete() }
        }
    }

    private func write() async {
        await action.run {
            let result = try await services.bulkWrite(KVBulkMode.entries(from: payload), in: namespace)
            onCompleted()
            return summary("Bulk write completed", result: result)
        }
    }

    private func delete() async {
        await action.run {
            let result = try await services.bulkDelete(KVBulkMode.keys(from: payload), in: namespace)
            onCompleted()
            return summary("Bulk delete completed", result: result)
        }
    }

    private func summary(_ prefix: String, result: KVBulkResult) -> String {
        [
            prefix,
            result.successfulKeyCount.map { "\($0) succeeded" },
            result.unsuccessfulKeys.flatMap { $0.isEmpty ? nil : "\($0.count) failed" }
        ]
        .compactMap(\.self)
        .joined(separator: " · ")
    }
}
