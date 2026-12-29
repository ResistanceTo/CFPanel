import SwiftUI

struct PagesDomainsView: View {
    @Environment(PagesViewModel.self) private var pages
    @AppStorage(DangerousOperationsSettings.advancedModeStorageKey) private var isDangerousModeEnabled = false
    let project: PagesProject

    @State private var loader = ScreenLoader<[PagesProjectDomain]>()
    @State private var action = ScreenAction()
    @State private var newDomainName = ""
    @State private var domainPendingDeletion: PagesProjectDomain?

    var body: some View {
        List {
            Section("Project") {
                LabeledContent("Name", value: project.name)
            }

            Section("Add Domain") {
                TextField("app.example.com", text: $newDomainName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .font(.system(.body, design: .monospaced))

                Button("Attach Domain", action: addDomain)
                    .disabled(newDomainName.trimmed.isEmpty || action.isRunning)

                Text("Create the domain here, then use the validation details below to finish DNS setup if Cloudflare requires it.")
                    .footnoteStyle()
            }

            MessageSection(message: action.message ?? loader.errorMessage)

            Section("Domains") {
                if loader.isLoadingInitially {
                    ProgressView("Loading Domains")
                } else if let domains = loader.value, domains.isEmpty == false {
                    ForEach(domains) { domain in
                        row(for: domain)
                    }
                } else {
                    Text("No custom domains attached.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Custom Domains")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .countdownConfirmationDialog(
            "Delete this custom domain?",
            presenting: $domainPendingDeletion,
            message: { domain in
                DangerousOperationMessage.destructive(
                    resource: "Pages custom domain",
                    name: domain.name,
                    scope: project.name,
                    impact: "Cloudflare will detach this hostname from the Pages project. Visitor traffic to this domain can stop reaching the project immediately."
                )
            },
            actionTitle: "Delete Domain"
        ) { domain in
            run {
                try await pages.delete(domain, project: project)
                return "Domain deleted."
            }
        }
    }

    private func row(for domain: PagesProjectDomain) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(domain.name)
                        .font(.system(.footnote, design: .monospaced).weight(.semibold))
                    Text(domain.statusTitle)
                        .footnoteStyle()
                }

                Spacer(minLength: 0)

                badge(for: domain.health)
            }

            if let validation = domain.validationData {
                details(validation.summary, record: validation.txtRecord, errorMessage: validation.errorMessage)
            }
            if let verification = domain.verificationData {
                details(verification.summary, record: nil, errorMessage: verification.errorMessage)
            }

            HStack {
                if domain.health != .active {
                    Button("Retry Validation") {
                        run {
                            try await pages.retryValidation(of: domain, project: project)
                            return "Domain validation retried for \(domain.name)."
                        }
                    }
                }
                Spacer(minLength: 0)
                if isDangerousModeEnabled {
                    Button("Delete Domain", role: .destructive) {
                        domainPendingDeletion = domain
                    }
                    .font(.caption.weight(.semibold))
                }
            }
            .buttonStyle(.borderless)
            .disabled(action.isRunning)
        }
        .padding(.vertical, 4)
    }

    private func badge(for health: PagesProjectDomain.Health) -> StatusBadge {
        switch health {
        case .active: StatusBadge(title: "Active", tint: .green)
        case .pending: StatusBadge(title: "Pending", tint: .orange)
        case .attention: StatusBadge(title: "Attention", tint: .red)
        case .unknown: StatusBadge(title: "Unknown", tint: .orange)
        }
    }

    @ViewBuilder
    private func details(_ summary: String, record: String?, errorMessage: String?) -> some View {
        Text(summary)
            .font(.caption)
            .foregroundStyle(.secondary)
        if let record {
            Text(record)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        if let errorMessage = errorMessage?.nonEmpty {
            Text(errorMessage)
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }

    private func addDomain() {
        let name = newDomainName.trimmed.lowercased()
        run {
            try await pages.addDomain(name, project: project)
            newDomainName = ""
            return "Domain attached."
        }
    }

    private func load() async {
        await loader.load { try await pages.loadDomains(project: project) }
    }

    private func run(_ operation: @escaping () async throws -> String) {
        Task {
            await action.run(operation)
            await load()
        }
    }
}
