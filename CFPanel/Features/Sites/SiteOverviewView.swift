import SwiftUI

struct SiteOverviewView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(ZoneSettingsViewModel.self) private var settings
    @State private var isConfirmingPause = false

    private var isPaused: Bool {
        settings.details?.isPaused == true
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                detailsCard
                pauseCard
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Overview")
        .task(id: workspace.selectedZoneID) { await settings.loadOverview() }
        .refreshable { await settings.loadOverview(force: true) }
        .countdownConfirmationDialog(
            "Pause Cloudflare for this site?",
            isPresented: $isConfirmingPause,
            message: DangerousOperationMessage.liveChange(
                resource: "Zone",
                name: workspace.selectedZone?.name ?? "the active site",
                from: "Active",
                to: "Paused",
                impact: "Traffic goes directly to your origin, without Cloudflare's security, caching, or certificates. Visitors can see your origin's IP address."
            ),
            actionTitle: "Pause Zone"
        ) {
            Task { await settings.setPaused(true) }
        }
    }

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Zone Overview")
                .font(.headline)

            if let details = settings.details {
                Group {
                    row("Status", value: String(localized: details.statusTitle))
                    row("Type", value: details.type.map { String(localized: $0.title) } ?? "Unknown")
                    row("Paused", value: details.isPaused ? "Yes" : "No")
                    row("Account", value: details.accountName ?? "Unavailable")
                    row("Registrar", value: details.originalRegistrar ?? "Unavailable")
                }

                if details.nameServers.isEmpty == false {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Assigned Nameservers")
                            .font(.subheadline.weight(.semibold))
                        ForEach(details.nameServers, id: \.self) { nameServer in
                            Text(nameServer)
                                .font(.system(.subheadline, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .truncationMode(.middle)
                                .textSelection(.enabled)
                        }
                    }
                }
            } else if settings.isBusy {
                ProgressView()
                    .frame(maxWidth: .infinity)
            } else if let failure = settings.overviewFailure {
                FailureLabel(message: failure)
            } else {
                ContentUnavailableView("No Zone Metadata", systemImage: "globe")
            }
        }
        .surfaceCard()
    }

    private func row(_ title: LocalizedStringResource, value: String) -> some View {
        LabeledContent {
            Text(value)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        } label: {
            Text(title)
                .lineLimit(1)
        }
        .font(.subheadline)
    }

    @ViewBuilder
    private var pauseCard: some View {
        if settings.details != nil {
            VStack(alignment: .leading, spacing: 12) {
                Text("Zone Status")
                    .font(.headline)
                Text(isPaused
                    ? "This zone is paused. All traffic is bypassing Cloudflare and going directly to your origin."
                    : "This zone is active. Cloudflare is processing traffic according to your configuration."
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)

                Button {
                    if isPaused {
                        Task { await settings.setPaused(false) }
                    } else {
                        isConfirmingPause = true
                    }
                } label: {
                    Label(
                        isPaused ? "Resume Zone" : "Pause Zone",
                        systemImage: isPaused ? "play.circle" : "pause.circle"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(isPaused ? .green : .orange)
                .disabled(settings.isBusy)
            }
            .surfaceCard()
        }
    }
}
