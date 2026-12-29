import SwiftUI

struct KVNamespaceView: View {
    @Environment(DataServicesViewModel.self) private var services
    let namespace: KVNamespace

    @State private var loader = ScreenLoader<KVKeyPage>()
    @State private var loadMore = ScreenAction()
    @State private var editorDraft: KVKeyDraft?
    @State private var bulkMode: KVBulkMode?

    var body: some View {
        List {
            Section("Namespace") {
                LabeledContent("Title", value: namespace.title)
                IdentifierRow("ID", value: namespace.id)
                LabeledContent(
                    "URL Encoding",
                    value: namespace.supportsURLEncoding == true ? "Supported" : "Standard"
                )
            }

            keysSection
        }
        .navigationTitle(namespace.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Actions") {
                    Button("New Key") { editorDraft = KVKeyDraft() }
                    Button("Bulk Write") { bulkMode = .write }
                    Button("Bulk Delete") { bulkMode = .delete }
                }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $editorDraft) { draft in
            KVKeyEditorView(namespace: namespace, draft: draft) {
                Task { await load() }
            }
        }
        .sheet(item: $bulkMode) { mode in
            KVBulkOperationView(namespace: namespace, mode: mode) {
                Task { await load() }
            }
        }
    }

    private var keysSection: some View {
        Section("Keys Preview") {
            if loader.isLoadingInitially {
                ProgressView("Loading Keys")
            } else if let page = loader.value, page.keys.isEmpty == false {
                ForEach(page.keys) { key in
                    NavigationLink {
                        KVValueView(namespace: namespace, key: key) {
                            Task { await load() }
                        }
                    } label: {
                        row(for: key)
                    }
                }

                if let cursor = page.nextCursor {
                    Button {
                        Task { await loadMoreKeys(after: cursor) }
                    } label: {
                        if loadMore.isRunning {
                            ProgressView("Loading More Keys")
                        } else {
                            Label("Load More Keys", systemImage: "arrow.down.circle")
                        }
                    }
                    .disabled(loadMore.isRunning)
                }
            } else if loader.errorMessage == nil {
                Text("No keys returned for this namespace.")
                    .foregroundStyle(.secondary)
            }

            if let errorMessage = loadMore.message ?? loader.errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func row(for key: KVKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(key.name)
                .font(.system(.footnote, design: .monospaced).weight(.semibold))
                .lineLimit(1)
                .truncationMode(.middle)

            Group {
                if let expirationDate = key.expirationDate {
                    Text("Expires \(expirationDate.shortDateTime)")
                }
                if let metadataSummary = key.metadataSummary {
                    Text(metadataSummary)
                        .lineLimit(2)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func load() async {
        await loader.load { try await services.loadKeys(in: namespace) }
    }

    private func loadMoreKeys(after cursor: String) async {
        await loadMore.run {
            let page = try await services.loadKeys(in: namespace, cursor: cursor)
            // A refresh may have replaced the list while this page was loading.
            if loader.value?.nextCursor == cursor {
                loader.value?.keys += page.keys
                loader.value?.nextCursor = page.nextCursor
            }
            return nil
        }
    }
}
