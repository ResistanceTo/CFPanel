import Foundation
import Observation

/// Email Routing and Email Sending for the selected zone.
@Observable
final class MailViewModel: WorkspaceScoped {
    private enum Resource: Hashable {
        case settings
        case dns
        case rules
        case catchAll
        case addresses
        case sending
    }

    private(set) var routingSettings: EmailRoutingSettings?
    private(set) var routingDNS = EmailRoutingDNSStatus()
    private(set) var routingRules: [EmailRoutingRule] = []
    private(set) var catchAll: EmailRoutingRule?
    private(set) var destinationAddresses: [EmailDestinationAddress] = []
    private(set) var sendingSubdomains: [EmailSendingSubdomain] = []

    @ObservationIgnored private let workspace: Workspace
    private let loader = ResourceLoader<Resource>()

    init(workspace: Workspace) {
        self.workspace = workspace
        workspace.register(self)
    }

    var isRefreshing: Bool {
        loader.isActive
    }

    /// Also true when the settings cannot be read, because that must not hide the way to set routing up.
    var canEnableRouting: Bool {
        routingSettings.map { $0.enabled == false } ?? (loader.failures[.settings] != nil)
    }

    var verifiedAddresses: [EmailDestinationAddress] {
        destinationAddresses.filter(\.isVerified)
    }

    var routingStatusMessage: String? {
        [(Resource.settings, "Settings"), (.dns, "DNS"), (.rules, "Rules"), (.catchAll, "Catch-all")]
            .compactMap { resource, title in loader.failures[resource].map { "\(title): \($0)" } }
            .joined(separator: "\n")
            .nonEmpty
    }

    var addressesStatusMessage: String? { loader.failures[.addresses] }
    var sendingStatusMessage: String? { loader.failures[.sending] }

    func resetZoneState() {
        for resource in [Resource.settings, .dns, .rules, .catchAll, .sending] {
            loader.forget(resource)
        }
        routingSettings = nil
        routingDNS = EmailRoutingDNSStatus()
        routingRules = []
        catchAll = nil
        sendingSubdomains = []
    }

    func resetAccountState() {
        loader.forget(.addresses)
        destinationAddresses = []
    }

    // MARK: - Loading

    /// Loads everything Email Routing needs at the same time. Each part can fail on its own.
    func loadRouting(force: Bool = false) async {
        async let settings: Void = loadSettings(force: force)
        async let dns: Void = loadDNS(force: force)
        async let rules: Void = loadRules(force: force)
        async let catchAll: Void = loadCatchAll(force: force)
        async let addresses: Void = loadAddresses(force: force)
        _ = await (settings, dns, rules, catchAll, addresses)
    }

    private func loadSettings(force: Bool) async {
        await loadZone(.settings, force: force) { api, zoneID in
            try await api.fetchEmailRoutingSettings(zoneID: zoneID)
        } apply: { [self] in
            routingSettings = $0
        }
    }

    private func loadDNS(force: Bool) async {
        await loadZone(.dns, force: force) { api, zoneID in
            try await api.fetchEmailRoutingDNS(zoneID: zoneID)
        } apply: { [self] in
            routingDNS = $0
        }
    }

    private func loadRules(force: Bool) async {
        await loadZone(.rules, force: force) { api, zoneID in
            try await api.listEmailRoutingRules(zoneID: zoneID)
        } apply: { [self] in
            routingRules = $0.sorted { ($0.priority ?? .max, $0.title) < ($1.priority ?? .max, $1.title) }
        }
    }

    private func loadCatchAll(force: Bool) async {
        await loadZone(.catchAll, force: force) { api, zoneID in
            try await api.fetchEmailRoutingCatchAll(zoneID: zoneID)
        } apply: { [self] in
            catchAll = $0
        }
    }

    func loadSending(force: Bool = false) async {
        await loadZone(.sending, force: force) { api, zoneID in
            do {
                return try await api.listEmailSendingSubdomains(zoneID: zoneID)
            } catch CloudflareAPIError.httpStatus(403 ... 404, _) {
                throw CloudflareAPIError.api("Email Sending is unavailable for this zone, token, or Cloudflare plan.")
            }
        } apply: { [self] in
            sendingSubdomains = $0.sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }
    }

    func loadDNSRecords(for subdomain: EmailSendingSubdomain) async throws -> [EmailDNSRecord] {
        try await workspace.api.fetchEmailSendingDNSRecords(
            zoneID: workspace.requireZoneID(),
            subdomainID: subdomain.id
        )
    }

    private func loadAddresses(force: Bool) async {
        await workspace.performLoad {
            try await workspace.loadAccountResource(.addresses, with: loader, force: force) { api, accountID in
                try await api.listEmailDestinationAddresses(accountID: accountID)
            } apply: { [self] in
                setAddresses($0)
            }
        }
    }

    private func loadZone<Value: Sendable>(
        _ resource: Resource,
        force: Bool,
        fetch: @escaping (CloudflareAPI, String) async throws -> Value,
        apply: @escaping (Value) -> Void
    ) async {
        await workspace.performLoad {
            try await workspace.loadZoneResource(resource, with: loader, force: force, fetch: fetch, apply: apply)
        }
    }

    // MARK: - Changes

    func enableRouting() async {
        await workspace.perform {
            _ = try await loader.track {
                try await workspace.changeZone { api, zoneID in
                    try await api.enableEmailRouting(zoneID: zoneID)
                } apply: {
                    routingSettings = $0
                }
            }
            workspace.notify("Email Routing enabled. Review the DNS records before expecting mail flow.")
        }
        await loadRouting(force: true)
    }

    func addDestinationAddress(_ email: String) async {
        await workspace.perform {
            let email = email.trimmed.lowercased()
            guard email.wholeMatch(of: /[^@\s]+@[^@\s]+\.[^@\s]+/) != nil else {
                throw CloudflareAPIError.api("Enter a valid destination email address.")
            }

            let address = try await loader.track {
                try await workspace.api.createEmailDestinationAddress(
                    accountID: workspace.requireAccountID(),
                    email: email
                )
            }
            setAddresses(destinationAddresses + [address])
            workspace.notify("Destination address created. Check your inbox to verify it.")
        }
    }

    func setCatchAll(destination: String) async {
        await workspace.perform {
            _ = try await loader.track {
                try await workspace.changeZone { api, zoneID in
                    try await api.updateEmailRoutingCatchAll(zoneID: zoneID, destination: destination)
                } apply: {
                    catchAll = $0
                }
            }
            workspace.notify("Catch-all updated.")
        }
    }

    private func setAddresses(_ addresses: [EmailDestinationAddress]) {
        destinationAddresses = addresses.sorted {
            if $0.isVerified != $1.isVerified {
                return $0.isVerified
            }
            return $0.email.localizedStandardCompare($1.email) == .orderedAscending
        }
    }
}
