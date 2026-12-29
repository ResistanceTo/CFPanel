import SwiftUI

struct EmailSendingView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(MailViewModel.self) private var mail

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ZoneContextCard()
                overviewCard
                subdomainsCard
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Email Sending")
        .task(id: workspace.selectedZoneID) { await mail.loadSending() }
        .refreshable { await mail.loadSending(force: true) }
    }

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Sending Mail")
                .font(.headline)

            Text("This page focuses on sending subdomain visibility and DNS readiness. Creation and deletion stay off mobile by default.")
                .footnoteStyle()

            HStack(spacing: 12) {
                StatPill(title: "Subdomains", value: mail.sendingSubdomains.count.formatted())
                StatPill(
                    title: "Status",
                    value: mail.sendingStatusMessage != nil
                        ? "Unavailable"
                        : (mail.sendingSubdomains.isEmpty ? "Idle" : "Loaded")
                )
            }

            if let message = mail.sendingStatusMessage, message.isEmpty == false {
                Text(message)
                    .footnoteStyle()
            }
        }
        .surfaceCard()
    }

    private var subdomainsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Sending Subdomains")
                .font(.headline)

            if mail.isRefreshing && mail.sendingSubdomains.isEmpty {
                ProgressView("Loading Email Sending")
            } else if mail.sendingSubdomains.isEmpty {
                Text(mail.sendingStatusMessage ?? "No Email Sending subdomains found.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(mail.sendingSubdomains) { subdomain in
                    NavigationLink {
                        EmailSendingSubdomainDetailView(subdomain: subdomain)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "paperplane")
                                .foregroundStyle(.blue)
                                .frame(width: 22)

                            Text(subdomain.name)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .truncationMode(.middle)

                            Spacer(minLength: 0)

                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .insetCard()
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .surfaceCard()
    }
}

private struct EmailSendingSubdomainDetailView: View {
    @Environment(MailViewModel.self) private var mail
    let subdomain: EmailSendingSubdomain

    @State private var loader = ScreenLoader<[EmailDNSRecord]>()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("DNS Records")
                        .font(.headline)
                    Text("These DNS records are required for sending mail from this subdomain.")
                        .footnoteStyle()
                }
                .surfaceCard()

                if loader.isLoadingInitially {
                    ProgressView("Loading DNS Records")
                        .frame(maxWidth: .infinity)
                } else if let errorMessage = loader.errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.secondary)
                } else if let records = loader.value, records.isEmpty == false {
                    ForEach(records) { record in
                        MailDNSRecordRow(record: record)
                    }
                } else {
                    Text("No DNS records returned for this subdomain.")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(subdomain.name)
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        await loader.load { try await mail.loadDNSRecords(for: subdomain) }
    }
}

struct MailDNSRecordRow: View {
    let record: EmailDNSRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(record.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(record.content)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .truncationMode(.middle)
                }

                Spacer(minLength: 0)

                StatusBadge(title: record.type, tint: .blue)
            }

            Text("TTL \(record.ttlText)\(record.priority.map { "  ·  Priority \($0)" } ?? "")")
                .footnoteStyle()
        }
        .insetCard()
    }
}
