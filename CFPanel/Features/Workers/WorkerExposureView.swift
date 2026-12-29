import SwiftUI

/// How the public can reach a Worker: workers.dev, zone routes, and custom domains.
struct WorkerExposureView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(WorkersViewModel.self) private var workers
    @AppStorage(DangerousOperationsSettings.advancedModeStorageKey) private var isDangerousModeEnabled = false
    let scriptName: String

    @State private var loader = ScreenLoader<WorkerExposureSnapshot>()
    @State private var action = ScreenAction()
    @State private var newRoutePattern = ""
    @State private var newDomain = ""
    @State private var routeBeingEdited: WorkerRoute?
    @State private var routePendingDeletion: WorkerRoute?
    @State private var domainPendingDeletion: WorkerDomain?
    @State private var isConfirmingSubdomainDeletion = false

    var body: some View {
        Form {
            Section("Context") {
                LabeledContent("Script", value: scriptName)
                LabeledContent("Zone", value: workspace.selectedZone?.name ?? "No zone selected")
            }

            OperationalNotesSection(notes: loader.value?.operationalNotes ?? [])
            subdomainSection
            routesSection
            domainsSection
            MessageSection(message: action.message)
            MessageSection("Error", message: loader.errorMessage)
        }
        .navigationTitle("Manage Exposure")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: workspace.selectedZoneID) { await load() }
        .refreshable { await load() }
        .sheet(item: $routeBeingEdited) { route in
            WorkerRouteEditorView(route: route) { pattern in
                try await workers.updateRoute(route, pattern: pattern, scriptName: scriptName)
                action.message = "Route updated."
                await load()
            }
        }
        .countdownConfirmationDialog(
            "Delete this route?",
            presenting: $routePendingDeletion,
            message: { route in
                DangerousOperationMessage.destructive(
                    resource: "Worker route",
                    name: route.pattern,
                    scope: workspace.selectedZone?.name,
                    impact: "Cloudflare will stop routing matching traffic to \(scriptName)."
                )
            },
            actionTitle: "Delete Route"
        ) { route in
            run {
                try await workers.deleteRoute(route)
                return "Route deleted."
            }
        }
        .countdownConfirmationDialog(
            "Delete this custom domain?",
            presenting: $domainPendingDeletion,
            message: { domain in
                DangerousOperationMessage.destructive(
                    resource: "Worker custom domain",
                    name: domain.hostname,
                    scope: scriptName,
                    impact: "Cloudflare will detach this hostname from the Worker. Visitor traffic to this domain can stop reaching the script immediately."
                )
            },
            actionTitle: "Delete Domain"
        ) { domain in
            run {
                try await workers.deleteDomain(domain)
                return "Custom domain deleted."
            }
        }
        .countdownConfirmationDialog(
            "Delete workers.dev binding?",
            isPresented: $isConfirmingSubdomainDeletion,
            message: DangerousOperationMessage.destructive(
                resource: "workers.dev binding",
                name: loader.value?.workersDevHostname ?? scriptName,
                scope: scriptName,
                impact: "Cloudflare will remove the public workers.dev hostname for this script. Existing zone routes and custom domains are not deleted."
            ),
            actionTitle: "Delete workers.dev Binding"
        ) {
            run {
                try await workers.deleteSubdomain(of: scriptName)
                return "workers.dev binding deleted."
            }
        }
    }

    // MARK: - workers.dev

    private var subdomainSection: some View {
        Section("workers.dev") {
            if let snapshot = loader.value {
                Group {
                    if snapshot.subdomainStatus.enabled {
                        publishedSubdomain(snapshot)
                    } else {
                        unpublishedSubdomain(snapshot.subdomainStatus)
                    }
                }
                .disabled(action.isRunning)
            } else if loader.isLoading {
                ProgressView("Loading workers.dev settings")
            }
        }
    }

    @ViewBuilder
    private func publishedSubdomain(_ snapshot: WorkerExposureSnapshot) -> some View {
        LabeledContent("Status", value: "Published on workers.dev")

        Toggle("Enable Preview URLs", isOn: .remote(snapshot.subdomainStatus.previewsEnabled) { isOn in
            await update(WorkerSubdomainStatus(enabled: true, previewsEnabled: isOn))
        })

        if isDangerousModeEnabled {
            Button("Delete workers.dev Binding", role: .destructive) {
                isConfirmingSubdomainDeletion = true
            }
        }

        if let hostname = snapshot.workersDevHostname {
            if let destination = URL(string: "https://\(hostname)") {
                Link(hostname, destination: destination)
                    .font(.system(.footnote, design: .monospaced))
            }
        } else {
            Text("workers.dev hostname unavailable for this account token.")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func unpublishedSubdomain(_ status: WorkerSubdomainStatus) -> some View {
        LabeledContent("Status", value: "No workers.dev route")

        Button("Enable workers.dev Binding") {
            Task { await update(WorkerSubdomainStatus(enabled: true, previewsEnabled: status.previewsEnabled)) }
        }

        Text("This creates a public workers.dev hostname for this script. Removing it later uses Cloudflare's delete endpoint and is shown as a delete action.")
            .footnoteStyle()
    }

    private func update(_ status: WorkerSubdomainStatus) async {
        await perform {
            try await workers.updateSubdomain(of: scriptName, to: status)
            return "workers.dev exposure updated."
        }
    }

    // MARK: - Routes

    private var routesSection: some View {
        Section {
            if workspace.selectedZoneID == nil {
                Text("Select a zone before managing Worker routes.")
                    .foregroundStyle(.secondary)
            } else {
                hostnameField("example.com/*", text: $newRoutePattern)
                Button("Add Route") {
                    let pattern = newRoutePattern.trimmed
                    run {
                        try await workers.addRoute(pattern, to: scriptName)
                        newRoutePattern = ""
                        return "Route created."
                    }
                }
                .disabled(newRoutePattern.trimmed.isEmpty || action.isRunning)

                if loader.isLoadingInitially {
                    ProgressView("Loading Routes")
                } else if let routes = loader.value?.routes {
                    if routes.isEmpty {
                        Text("No routes are attached to this script in the selected zone.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(routes, content: row)
                } else {
                    Text("Route visibility is unavailable for this zone or token.")
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Zone Routes")
        } footer: {
            Text("Use host or wildcard patterns such as `example.com/*` or `api.example.com/*`.")
        }
    }

    private func row(for route: WorkerRoute) -> some View {
        HStack(spacing: 12) {
            Text(route.pattern)
                .font(.system(.footnote, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: 0)

            Button("Edit") { routeBeingEdited = route }
            if isDangerousModeEnabled {
                Button("Delete", role: .destructive) { routePendingDeletion = route }
            }
        }
        // Without an explicit style, tapping a form row triggers all of its buttons.
        .buttonStyle(.borderless)
        .disabled(action.isRunning)
    }

    // MARK: - Custom domains

    private var domainsSection: some View {
        Section {
            if workspace.selectedZoneID == nil {
                Text("Select a zone before attaching Worker custom domains.")
                    .foregroundStyle(.secondary)
            } else {
                hostnameField("app.example.com", text: $newDomain)
                Button("Attach Domain") {
                    let hostname = newDomain.trimmed.lowercased()
                    run {
                        try await workers.attachDomain(hostname, to: scriptName)
                        newDomain = ""
                        return "Custom domain attached."
                    }
                }
                .disabled(newDomain.trimmed.isEmpty || action.isRunning)

                if loader.isLoadingInitially {
                    ProgressView("Loading Domains")
                } else if let domains = loader.value?.domains {
                    if domains.isEmpty {
                        Text("No custom domains are attached to this script.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(domains, content: row)
                } else {
                    Text("Custom domain visibility is unavailable for this token.")
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Custom Domains")
        } footer: {
            Text("Attach hostnames in the selected zone, such as `app.example.com`.")
        }
    }

    private func row(for domain: WorkerDomain) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(domain.hostname)
                    .font(.system(.footnote, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let zoneName = domain.zoneName {
                    Text(zoneName)
                        .footnoteStyle()
                }
            }

            Spacer(minLength: 0)

            if isDangerousModeEnabled {
                Button("Delete", role: .destructive) { domainPendingDeletion = domain }
                    .buttonStyle(.borderless)
                    .disabled(action.isRunning)
            }
        }
    }

    // MARK: - Helpers

    private func hostnameField(_ prompt: String, text: Binding<String>) -> some View {
        TextField(prompt, text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.URL)
            .font(.system(.body, design: .monospaced))
    }

    private func load() async {
        await loader.load { try await workers.loadExposure(of: scriptName) }
    }

    private func perform(_ operation: () async throws -> String) async {
        await action.run(operation)
        await load()
    }

    private func run(_ operation: @escaping () async throws -> String) {
        Task { await perform(operation) }
    }
}

private struct WorkerRouteEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let save: (String) async throws -> Void
    @State private var pattern: String
    @State private var action = ScreenAction()

    init(route: WorkerRoute, save: @escaping (String) async throws -> Void) {
        self.save = save
        _pattern = State(initialValue: route.pattern)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Route") {
                    TextField("example.com/*", text: $pattern)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.system(.body, design: .monospaced))
                }
                MessageSection("Error", message: action.message)
            }
            .navigationTitle("Edit Route")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            await action.run {
                                try await save(pattern.trimmed)
                                dismiss()
                                return nil
                            }
                        }
                    }
                    .disabled(pattern.trimmed.isEmpty || action.isRunning)
                }
            }
        }
        .presentationDetents([.medium])
        .interactiveDismissDisabled(action.isRunning)
    }
}
