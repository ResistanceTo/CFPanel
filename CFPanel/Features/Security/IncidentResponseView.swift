import SwiftUI

/// Fast mitigations for the active site: Under Attack Mode and cache purges.
struct IncidentResponseView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(SecurityViewModel.self) private var security
    @State private var purgeURLs = ""
    @State private var isConfirmingPurgeEverything = false
    @State private var isConfirmingURLPurge = false

    private var zoneName: String {
        workspace.selectedZone?.name ?? "the active site"
    }

    var body: some View {
        Form {
            MessageSection(message: security.loadFailure)
            emergencyControlsSection
            cachePurgeSection
        }
        .navigationTitle("Incident Response")
        .task(id: workspace.selectedZoneID) { await security.loadSecurityLevel() }
        .refreshable { await security.loadSecurityLevel(force: true) }
        .countdownConfirmationDialog(
            "Purge all cached assets for the active site?",
            isPresented: $isConfirmingPurgeEverything,
            message: DangerousOperationMessage.destructive(
                resource: "Cache",
                name: zoneName,
                impact: "Cloudflare will evict all cached assets globally. Origin traffic may increase until cache warms again.",
                irreversible: false
            ),
            actionTitle: "Purge Everything"
        ) {
            Task { await security.purgeEverything() }
        }
        .countdownConfirmationDialog(
            "Purge listed URLs?",
            isPresented: $isConfirmingURLPurge,
            message: urlPurgeMessage,
            actionTitle: "Purge Listed URLs"
        ) {
            Task { await security.purge(urlsIn: purgeURLs) }
        }
    }

    private var emergencyControlsSection: some View {
        Section("Emergency Controls") {
            Text("Use these actions when you need a fast response on the road. They affect the active site immediately.")
                .foregroundStyle(.secondary)

            if let zone = workspace.selectedZone {
                LabeledContent("Active Site", value: zone.name)
            } else {
                Label(
                    "Select an active site in Sites before using emergency actions.",
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(.orange)
            }

            UnderAttackModeControl()

            Text("Under Attack Mode is reversible, but it changes how Cloudflare challenges incoming traffic right away.")
                .footnoteStyle()
        }
    }

    private var cachePurgeSection: some View {
        Section("Cache Purge") {
            Group {
                Button("Purge Everything") {
                    isConfirmingPurgeEverything = true
                }
                .buttonStyle(.bordered)

                Text("Purge Everything clears the active site's cached assets globally and can increase origin load until the cache is warm again.")
                    .footnoteStyle()

                Text("Add one URL per line. Use this when you only want to flush a subset of assets.")
                    .foregroundStyle(.secondary)

                Text("Limit 30 URLs per request. URLs must belong to the active site.")
                    .footnoteStyle()

                TextEditor(text: $purgeURLs)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .frame(minHeight: 120)
                    .insetCard()

                Button("Purge Listed URLs") {
                    isConfirmingURLPurge = true
                }
                .buttonStyle(.borderedProminent)
                .disabled(purgeURLs.trimmed.isEmpty)
            }
            .disabled(security.isPerformingAction || workspace.selectedZoneID == nil)
        }
    }

    private var urlPurgeMessage: String {
        let urls = purgeURLs.trimmedLines
        let preview = urls.prefix(3).joined(separator: "\n")
        return DangerousOperationMessage.destructive(
            resource: "Cache entries",
            name: urls.count > 3 ? "\(preview)\n...and \(urls.count - 3) more" : preview,
            scope: zoneName,
            impact: "Cloudflare will evict the listed cached URLs globally. Origin traffic for those URLs may increase until cache warms again.",
            irreversible: false
        )
    }
}
