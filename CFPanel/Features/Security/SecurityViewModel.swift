import Foundation
import Observation

/// Under Attack Mode and cache purges: what the user reaches for during an incident.
@Observable
final class SecurityViewModel: WorkspaceScoped {
    static let maxPurgeURLCount = 30

    private enum Resource {
        case securityLevel
    }

    private(set) var securityLevel: SecurityLevel?
    private(set) var isPerformingAction = false

    /// The level to go back to when Under Attack Mode is turned off.
    @ObservationIgnored private var previousLevel: SecurityLevel = .medium
    @ObservationIgnored private let workspace: Workspace
    private let loader = ResourceLoader<Resource>()

    init(workspace: Workspace) {
        self.workspace = workspace
        workspace.register(self)
    }

    /// Nil until the level is loaded.
    var isUnderAttackModeEnabled: Bool? {
        securityLevel.map { $0 == .underAttack }
    }

    var loadFailure: String? { loader.failures[.securityLevel] }

    func resetZoneState() {
        loader.reset()
        securityLevel = nil
        previousLevel = .medium
    }

    func loadSecurityLevel(force: Bool = false) async {
        await workspace.performLoad {
            try await workspace.loadZoneResource(.securityLevel, with: loader, force: force) { api, zoneID in
                try await api.fetchSetting(.securityLevel, zoneID: zoneID)
            } apply: { [self] level in
                setLevel(level ?? .medium)
            }
        }
    }

    func setUnderAttackMode(_ enabled: Bool) async {
        await performAction {
            let level = try await workspace.changeZone { api, zoneID in
                try await api.updateSetting(
                    .securityLevel,
                    to: enabled ? .underAttack : previousLevel,
                    zoneID: zoneID
                )
            } apply: {
                setLevel($0)
            }
            workspace.notify(DangerousOperationMessage.changeNotice(
                resource: "Under Attack Mode",
                from: enabled == false,
                to: level == .underAttack
            ))
        }
    }

    private func setLevel(_ level: SecurityLevel) {
        securityLevel = level
        if level != .underAttack {
            previousLevel = level
        }
    }

    // MARK: - Cache purge

    func purgeEverything() async {
        await performAction {
            let zoneID = try workspace.requireZoneID()
            try await DangerousActionAuthorizer.authorize(
                reason: "Confirm purging all cached assets for \(zoneName)."
            )
            try await workspace.api.purgeEverything(zoneID: zoneID)
            workspace.notify("Cache purge submitted.")
        }
    }

    func purge(urlsIn text: String) async {
        await performAction {
            let zoneID = try workspace.requireZoneID()
            let urls = try Self.validatedPurgeURLs(in: text, zoneName: workspace.selectedZone?.name)
            try await DangerousActionAuthorizer.authorize(
                reason: "Confirm purging \(urls.count) cached URLs for \(zoneName)."
            )
            try await workspace.api.purge(urls: urls, zoneID: zoneID)
            workspace.notify("Custom purge submitted.")
        }
    }

    static func validatedPurgeURLs(in text: String, zoneName: String?) throws -> [String] {
        let urls = text.trimmedLines
        guard urls.isEmpty == false else {
            throw CloudflareAPIError.api("Add at least one URL to purge.")
        }
        guard urls.count <= maxPurgeURLCount else {
            throw CloudflareAPIError.api(
                "Purge at most \(maxPurgeURLCount) URLs at a time to stay within Cloudflare's custom purge request limit."
            )
        }

        func host(of url: String) -> String? {
            guard let components = URLComponents(string: url),
                  ["http", "https"].contains(components.scheme?.lowercased())
            else {
                return nil
            }
            return components.host?.lowercased().nonEmpty
        }

        let invalidURLs = urls.filter { host(of: $0) == nil }
        guard invalidURLs.isEmpty else {
            throw CloudflareAPIError.api(
                "Only valid http:// or https:// URLs can be purged. Check: \(invalidURLs.prefix(2).joined(separator: ", "))"
            )
        }

        if let zoneName {
            let zoneHost = zoneName.lowercased()
            let foreignURLs = urls.filter { url in
                host(of: url).map { $0 == zoneHost || $0.hasSuffix(".\(zoneHost)") } == false
            }
            guard foreignURLs.isEmpty else {
                throw CloudflareAPIError.api(
                    "Only purge URLs for \(zoneName). Check: \(foreignURLs.prefix(2).joined(separator: ", "))"
                )
            }
        }
        return urls
    }

    private var zoneName: String {
        workspace.selectedZone?.name ?? "the active site"
    }

    private func performAction(_ action: () async throws -> Void) async {
        isPerformingAction = true
        defer { isPerformingAction = false }
        await workspace.perform(action)
    }
}
