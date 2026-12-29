import SwiftUI

struct SettingsView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(AuthenticationViewModel.self) private var authentication
    @AppStorage("pinned_zone_id") private var pinnedZoneID = ""

    var body: some View {
        NavigationStack {
            Form {
                startupSection
                ConnectionSection(session: workspace.session)
                DangerousModeSection()
                projectSection

                Section("Session") {
                    Button("Sign Out", role: .destructive) {
                        Task { await authentication.signOut() }
                    }
                    Text("Signing out removes the saved Cloudflare credential from this device and clears the local workspace session.")
                        .footnoteStyle()
                }
            }
            .navigationTitle("Settings")
            .refreshable { await workspace.refresh(preferredZoneID: pinnedZoneID) }
        }
    }

    private var startupSection: some View {
        Section("Startup") {
            Picker("Default Site", selection: defaultZoneID) {
                Text("None").tag("")
                ForEach(workspace.zones) { zone in
                    Text(zone.name).tag(zone.id)
                }
            }

            Button("Clear Default Site") {
                pinnedZoneID = ""
            }
            .disabled(pinnedZoneID.isEmpty)

            Text("Settings only controls startup preference. Active site switching and site status live in Sites.")
                .footnoteStyle()
        }
    }

    private var projectSection: some View {
        Section("Project") {
            NavigationLink {
                SupportCFPanelView()
            } label: {
                DetailedMenuRow(
                    title: "About & Support CFPanel",
                    detail: "Why CFPanel stays free, how it is maintained, and optional ways to help keep it sustainable."
                )
            }

            NavigationLink {
                PrivacyAndPermissionsView()
            } label: {
                DetailedMenuRow(
                    title: "Privacy & Permissions",
                    detail: "Credential storage, local diagnostics, and recommended token or OAuth scopes."
                )
            }

            Text("If CFPanel is useful in your daily Cloudflare work, optional support helps fund maintenance, testing, App Store costs, and ongoing API compatibility work without putting the app behind a paywall.")
                .footnoteStyle()
        }
    }

    /// Shows "None" when the default site is no longer part of the account.
    private var defaultZoneID: Binding<String> {
        Binding(
            get: { workspace.zones.contains { $0.id == pinnedZoneID } ? pinnedZoneID : "" },
            set: { pinnedZoneID = $0 }
        )
    }
}

private struct ConnectionSection: View {
    let session: AccountSession?

    var body: some View {
        Section("Connection") {
            LabeledContent("Token Storage", value: String(localized: "This Device"))

            if let session {
                let isOAuth = session.method == .oauth
                if isOAuth {
                    LabeledContent("OAuth Account", value: session.oauthAccountName ?? "Not Resolved")
                    if session.oauthGrantedScopes.isEmpty == false {
                        LabeledContent("OAuth Scopes", value: session.oauthGrantedScopes.count.formatted())
                    }
                }

                IdentifierRow("Account ID", value: session.accountID)
                LabeledContent("Token Status", value: String(localized: session.tokenVerification.status.title))
                if isOAuth == false {
                    IdentifierRow("Token ID", value: session.tokenVerification.id.middleEllipsizedToken)
                }
                if let expiresOn = session.tokenVerification.expiresOn {
                    LabeledContent("Expires", value: expiresOn.shortDateTime)
                }
                if let notBefore = session.tokenVerification.notBefore {
                    LabeledContent("Valid From", value: notBefore.shortDateTime)
                }

                Text(isOAuth
                    ? "To change OAuth scopes, sign out and authorize again with a different permission set."
                    : "To change account scope, sign out and reconnect with a different token.")
                    .footnoteStyle()
            }
        }
    }
}

/// Reveals permanent delete controls throughout the app. Turning it on requires device authentication.
private struct DangerousModeSection: View {
    @AppStorage(DangerousOperationsSettings.advancedModeStorageKey) private var isEnabled = false
    @State private var action = ScreenAction()

    var body: some View {
        Section("Asset Protection") {
            Toggle("Advanced Dangerous Mode", isOn: .remote(isEnabled, update: setEnabled))
                .tint(.red)
                .disabled(action.isRunning)

            Text("When off, permanent delete controls are hidden. Turning it on requires device authentication; each delete still requires authentication and a confirmation countdown.")
                .footnoteStyle()

            if let message = action.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private func setEnabled(_ enabled: Bool) async {
        await action.run {
            if enabled {
                try await DangerousActionAuthorizer.authorize(
                    reason: "Confirm enabling Advanced Dangerous Mode in CFPanel."
                )
            }
            isEnabled = enabled
            return nil
        }
    }
}

private struct PrivacyAndPermissionsView: View {
    private static let permissions: [(title: LocalizedStringResource, detail: LocalizedStringResource)] = [
        (
            "Zones and site overview",
            "Zone:Read is the baseline permission for loading zone inventory and site details."
        ),
        (
            "DNS and mail routing",
            "Add DNS:Read/Edit and Email Routing permissions only if you want CFPanel to inspect or mutate those surfaces."
        ),
        (
            "Security, cache, and settings",
            "Add Zone Settings:Read/Edit and Cache Purge for SSL/TLS, security level, HSTS, cache controls, and incident response."
        ),
        (
            "Account products",
            "Pages, Workers, R2, D1, KV, Queues, Vectorize, and Hyperdrive require account-level product permissions."
        )
    ]

    var body: some View {
        Form {
            Section("Privacy") {
                Text("Operational data is requested from Cloudflare as needed. Request diagnostics redact resource identifiers before local storage.")
                    .footnoteStyle()
            }

            Section("Token Permissions") {
                ForEach(Self.permissions.indices, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Self.permissions[index].title)
                            .font(.subheadline.weight(.semibold))
                        Text(Self.permissions[index].detail)
                            .footnoteStyle()
                    }
                    .padding(.vertical, 2)
                }

                Text("For Account Token mode, confirm that the configured account token matches the 32-character account ID in CFPanel. For OAuth mode, sign out and authorize again if required scopes are missing.")
                    .footnoteStyle()
            }
        }
        .navigationTitle("Privacy & Permissions")
    }
}
