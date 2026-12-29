import SwiftUI
import UniformTypeIdentifiers

struct DNSZoneFileView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(DNSViewModel.self) private var dns

    @State private var isWorking = false
    @State private var showImporter = false
    @State private var exportDocument = TextExportDocument(text: "")
    @State private var exportFileName = "zone.txt"
    @State private var showExporter = false
    @State private var forceProxiedImport = false
    @State private var statusMessage: String?
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section("BIND Tools") {
                Text("Import or export DNS records using Cloudflare's BIND-compatible zone file endpoints.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Toggle("Force Imported Records Proxied", isOn: $forceProxiedImport)

                Button("Export Zone File") {
                    Task { await exportZoneFile() }
                }
                .disabled(isWorking || workspace.selectedZoneID == nil)

                Button("Import Zone File") {
                    showImporter = true
                }
                .disabled(isWorking || workspace.selectedZoneID == nil)
            }

            Section("Notes") {
                Label("Export returns a BIND-style zone file snapshot for the selected zone.", systemImage: "doc.text")
                Label("Import uploads a zone file to Cloudflare and refreshes DNS records after completion.", systemImage: "square.and.arrow.down")
            }

            if let statusMessage {
                Section {
                    Label(statusMessage, systemImage: "checkmark.circle")
                        .foregroundStyle(.green)
                }
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
        }
        .navigationTitle("Zone File")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.plainText, .text],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                Task { await importZoneFile(from: url) }
            case .failure(let error):
                show(error)
            }
        }
        .fileExporter(
            isPresented: $showExporter,
            document: exportDocument,
            contentType: .plainText,
            defaultFilename: exportFileName
        ) { result in
            switch result {
            case .success:
                statusMessage = "Zone file export ready."
            case .failure(let error):
                show(error)
            }
        }
    }

    private func exportZoneFile() async {
        isWorking = true
        defer { isWorking = false }

        do {
            let zoneName = workspace.selectedZone?.name.replacingOccurrences(of: ".", with: "-") ?? "zone"
            exportDocument = TextExportDocument(text: try await dns.exportZoneFile())
            exportFileName = "\(zoneName)-cloudflare-zone.txt"
            showExporter = true
            errorMessage = nil
        } catch {
            show(error)
        }
    }

    private func importZoneFile(from url: URL) async {
        isWorking = true
        defer { isWorking = false }

        do {
            let result = try await dns.importZoneFile(
                name: url.lastPathComponent,
                data: Self.readFile(at: url),
                proxied: forceProxiedImport
            )
            statusMessage = "Imported \(result.recordsAdded) records from \(result.recordsParsed) parsed entries."
            errorMessage = nil
        } catch {
            show(error)
        }
    }

    /// Files from iCloud Drive or another provider may have to be downloaded first, so this must not
    /// block the main thread.
    @concurrent
    nonisolated private static func readFile(at url: URL) async throws -> Data {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer {
            if isScoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        return try Data(contentsOf: url)
    }

    private func show(_ error: any Error) {
        guard error.isCancellation == false else { return }
        statusMessage = nil
        errorMessage = error.localizedDescription
    }
}
