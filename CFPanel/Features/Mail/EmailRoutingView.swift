import SwiftUI

struct EmailRoutingView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(MailViewModel.self) private var mail
    @State private var isConfirmingEnable = false
    @State private var newDestinationEmail = ""
    @State private var catchAllDestinationEmail = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ZoneContextCard()
                overviewCard
                dnsCard
                destinationAddressesCard
                catchAllCard
                routingRulesCard
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Email Routing")
        .task(id: workspace.selectedZoneID) { await mail.loadRouting() }
        .refreshable { await mail.loadRouting(force: true) }
        .onChange(of: CatchAllOptions(mail), initial: true) { _, options in
            catchAllDestinationEmail = options.selection(keeping: catchAllDestinationEmail)
        }
        .countdownConfirmationDialog(
            "Enable Email Routing for this site?",
            isPresented: $isConfirmingEnable,
            message: DangerousOperationMessage.liveChange(
                resource: "Email Routing",
                name: workspace.selectedZone?.name ?? "the active site",
                from: "Disabled",
                to: "Enabled",
                impact: "Cloudflare adds and locks the MX and SPF records it needs. If another provider receives mail for this domain today, delivery can change."
            ),
            actionTitle: "Enable Email Routing"
        ) {
            Task { await mail.enableRouting() }
        }
    }

    /// What decides the preselected catch-all destination.
    private struct CatchAllOptions: Equatable {
        let currentDestination: String?
        let verifiedEmails: [String]

        init(_ mail: MailViewModel) {
            currentDestination = mail.catchAll?.forwardAddresses.first
            verifiedEmails = mail.verifiedAddresses.map(\.email)
        }

        func selection(keeping selection: String) -> String {
            if let currentDestination, verifiedEmails.contains(currentDestination) {
                return currentDestination
            }
            return verifiedEmails.contains(selection) ? selection : verifiedEmails.first ?? ""
        }
    }

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Receiving Mail")
                .font(.headline)

            Text("This page focuses on safe, high-frequency Email Routing tasks: setup checks, destination addresses, catch-all forwarding, and rule visibility.")
                .footnoteStyle()

            HStack(spacing: 12) {
                StatPill(
                    title: "Status",
                    value: mail.routingSettings.map { String(localized: $0.enabled ? "Enabled" : "Disabled") } ?? "—"
                )
                StatPill(
                    title: "Rules",
                    value: mail.routingRules.count.formatted()
                )
                StatPill(
                    title: "Verified",
                    value: mail.verifiedAddresses.count.formatted()
                )
            }

            if let status = mail.routingSettings?.status, status.isEmpty == false {
                Text(status.humanized)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if let message = mail.routingStatusMessage, message.isEmpty == false {
                Text(message)
                    .footnoteStyle()
            }

            if mail.canEnableRouting {
                Button {
                    isConfirmingEnable = true
                } label: {
                    Label("Enable Email Routing", systemImage: "envelope.badge")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(mail.isRefreshing)

                Text("Cloudflare will provision Email Routing and tell you which DNS records must exist before mail can flow.")
                    .footnoteStyle()
            }
        }
        .surfaceCard()
    }

    private var dnsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("DNS Setup")
                .font(.headline)

            if mail.routingDNS.records.isEmpty && mail.routingDNS.issues.isEmpty {
                Text("No Email Routing DNS records are available yet.")
                    .foregroundStyle(.secondary)
            } else {
                if mail.routingDNS.issues.isEmpty == false {
                    ForEach(mail.routingDNS.issues, id: \.self) { issue in
                        Label(issue.message, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                            .font(.footnote)
                    }
                }

                ForEach(mail.routingDNS.records) { record in
                    MailDNSRecordRow(record: record)
                }
            }
        }
        .surfaceCard()
    }

    private var destinationAddressesCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Destination Addresses")
                .font(.headline)

            Text("Add inboxes that can receive forwarded mail. Cloudflare requires inbox verification before a destination can be used in rules.")
                .footnoteStyle()

            HStack(spacing: 12) {
                TextField("name@example.com", text: $newDestinationEmail)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.emailAddress)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(.quinary, in: .rect(cornerRadius: 16))

                Button("Add") {
                    let email = newDestinationEmail
                    newDestinationEmail = ""
                    Task {
                        await mail.addDestinationAddress(email)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(mail.isRefreshing || newDestinationEmail.trimmed.isEmpty)
            }

            if let message = mail.addressesStatusMessage, message.isEmpty == false {
                Text(message)
                    .footnoteStyle()
            }

            if mail.destinationAddresses.isEmpty {
                Text("No destination addresses configured.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(mail.destinationAddresses) { address in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: address.isVerified ? "checkmark.seal.fill" : "clock.badge")
                            .foregroundStyle(address.isVerified ? .green : .orange)
                            .frame(width: 22)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(address.email)
                                .font(.subheadline.weight(.semibold))
                            Text(address.isVerified ? "Verified and ready for routing rules." : "Pending inbox verification.")
                                .footnoteStyle()
                        }

                        Spacer(minLength: 0)

                        StatusBadge(
                            title: address.isVerified ? "Verified" : "Pending",
                            tint: address.isVerified ? .green : .orange
                        )
                    }
                    .insetCard()
                }
            }
        }
        .surfaceCard()
    }

    private var catchAllCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Catch-all")
                .font(.headline)

            if let catchAll = mail.catchAll {
                Text(catchAll.forwardAddresses.isEmpty ? "A catch-all rule exists, but its forward target could not be resolved." : "Current target: \(catchAll.forwardAddresses.joined(separator: ", "))")
                    .footnoteStyle()
            } else {
                Text("No catch-all rule is configured yet.")
                    .footnoteStyle()
            }

            if mail.verifiedAddresses.isEmpty {
                Text("Add and verify at least one destination address before configuring a catch-all.")
                    .foregroundStyle(.secondary)
            } else {
                Picker("Forward To", selection: $catchAllDestinationEmail) {
                    ForEach(mail.verifiedAddresses) { address in
                        Text(address.email).tag(address.email)
                    }
                }
                .pickerStyle(.menu)

                Button {
                    let destination = catchAllDestinationEmail
                    Task {
                        await mail.setCatchAll(destination: destination)
                    }
                } label: {
                    Label("Save Catch-all", systemImage: "arrowshape.turn.up.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(mail.isRefreshing || catchAllDestinationEmail.isEmpty)
            }
        }
        .surfaceCard()
    }

    private var routingRulesCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Routing Rules")
                .font(.headline)

            Text("Rules are shown read-only on mobile so you can audit routing safely without exposing destructive actions by default.")
                .footnoteStyle()

            if mail.routingRules.isEmpty {
                Text("No explicit Email Routing rules found.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(mail.routingRules) { rule in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(rule.title)
                                    .font(.subheadline.weight(.semibold))
                                Text(rule.matcherSummary)
                                    .footnoteStyle()
                            }

                            Spacer(minLength: 0)

                            StatusBadge(
                                title: rule.isEnabled ? "Active" : "Disabled",
                                tint: rule.isEnabled ? .green : .orange
                            )
                        }

                        Text(rule.actionSummary)
                            .footnoteStyle()
                    }
                    .insetCard()
                }
            }
        }
        .surfaceCard()
    }
}
