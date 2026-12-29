import Foundation
import Observation

/// Every setting of the selected zone, loaded page by page as the user opens them.
@Observable
final class ZoneSettingsViewModel: WorkspaceScoped {
    private enum Resource: Hashable {
        case overview
        case dnsSettings
        /// A value under `/zones/{id}/settings`, by its ID.
        case setting(String)
    }

    private(set) var details: CloudflareZoneDetails?
    private(set) var dnsSettings: ZoneDNSSettings?
    /// Settings that are not loaded yet have no entry.
    private(set) var toggles: [ZoneToggle: ZoneToggleState] = [:]
    private(set) var sslMode: CloudflareSSLMode?
    private(set) var minimumTLSVersion: MinimumTLSVersion?
    private(set) var hsts: HSTSSettings?
    private(set) var cacheLevel: CacheLevel?
    private(set) var browserCacheTTL: Int?

    @ObservationIgnored private let workspace: Workspace
    private let loader = ResourceLoader<Resource>()

    init(workspace: Workspace) {
        self.workspace = workspace
        workspace.register(self)
    }

    /// Whether controls must wait, for a load or for an earlier change.
    var isBusy: Bool {
        loader.isActive
    }

    var overviewFailure: String? { loader.failures[.overview] }
    var dnsSettingsFailure: String? { loader.failures[.dnsSettings] }

    /// Why the latest load of a setting failed.
    func failure<Value>(of setting: ZoneSetting<Value>) -> String? {
        loader.failures[.setting(setting.id)]
    }

    func resetZoneState() {
        loader.reset()
        details = nil
        dnsSettings = nil
        toggles = [:]
        sslMode = nil
        minimumTLSVersion = nil
        hsts = nil
        cacheLevel = nil
        browserCacheTTL = nil
    }

    // MARK: - Overview and DNS

    func loadOverview(force: Bool = false) async {
        await load(.overview, force: force) { api, zoneID in
            try await api.fetchZoneDetails(zoneID: zoneID)
        } apply: { [self] in
            details = $0
        }
    }

    func setPaused(_ isPaused: Bool) async {
        await change { api, zoneID in
            try await api.updateZonePaused(zoneID: zoneID, paused: isPaused)
        } apply: {
            details = $0
        } notice: { _ in
            isPaused ? "Zone paused." : "Zone resumed."
        }
    }

    func loadDNSSettings(force: Bool = false) async {
        await load(.dnsSettings, force: force) { api, zoneID in
            try await api.fetchDNSSettings(zoneID: zoneID)
        } apply: { [self] in
            dnsSettings = $0
        }
    }

    // MARK: - Toggles

    /// Loads the toggles of a page. Each one can fail on its own, and pages that share a toggle share its value.
    func loadToggles(_ group: [ZoneToggle], force: Bool = false) async {
        await withTaskGroup { tasks in
            for toggle in group {
                tasks.addTask { await self.loadToggle(toggle, force: force) }
            }
        }
    }

    private func loadToggle(_ toggle: ZoneToggle, force: Bool) async {
        let unavailable = ZoneToggleState.unavailable(
            "\(toggle.title) is unavailable for this zone, token, or Cloudflare plan."
        )
        await load(.setting(toggle.rawValue), force: force) { api, zoneID in
            do {
                return try await api.fetchSetting(.toggle(toggle), zoneID: zoneID).map { .value($0) } ?? unavailable
            } catch let error as CloudflareAPIError where error.isUndefinedZoneSetting {
                return unavailable
            }
        } apply: { [self] in
            toggles[toggle] = $0
        }
    }

    func setToggle(_ toggle: ZoneToggle, enabled: Bool) async {
        let previous = toggles[toggle]?.isOn
        await change(.toggle(toggle), to: enabled) { [self] in
            toggles[toggle] = .value($0)
        } notice: {
            DangerousOperationMessage.changeNotice(resource: toggle.title, from: previous, to: $0)
        }
    }

    // MARK: - SSL/TLS

    func loadTLS(force: Bool = false) async {
        await loadTogether(
            { await self.load(.sslMode, force: force) { self.sslMode = $0 } },
            { await self.load(.minimumTLSVersion, force: force) { self.minimumTLSVersion = $0 } },
            { await self.load(.hsts, force: force) { self.hsts = $0 } },
            { await self.loadToggles(ZoneToggle.https, force: force) }
        )
    }

    func setSSLMode(_ mode: CloudflareSSLMode) async {
        let previous = sslMode
        await change(.sslMode, to: mode) { [self] in
            sslMode = $0
        } notice: {
            DangerousOperationMessage.changeNotice(
                resource: "SSL mode",
                from: previous.map { String(localized: $0.title) },
                to: String(localized: $0.title)
            )
        }
    }

    func setMinimumTLSVersion(_ version: MinimumTLSVersion) async {
        let previous = minimumTLSVersion
        await change(.minimumTLSVersion, to: version) { [self] in
            minimumTLSVersion = $0
        } notice: {
            DangerousOperationMessage.changeNotice(
                resource: "Minimum TLS version",
                from: previous?.title,
                to: $0.title
            )
        }
    }

    func updateHSTS(_ update: (HSTSSettings) -> HSTSSettings) async {
        guard let previous = hsts else { return }
        await change(.hsts, to: update(previous)) { [self] in
            hsts = $0
        } notice: {
            DangerousOperationMessage.changeNotice(resource: "HSTS", from: previous.summary, to: $0.summary)
        }
    }

    // MARK: - Caching

    func loadCaching(force: Bool = false) async {
        await loadTogether(
            { await self.load(.cacheLevel, force: force) { self.cacheLevel = $0 } },
            { await self.load(.browserCacheTTL, force: force) { self.browserCacheTTL = $0 } },
            { await self.loadToggles(ZoneToggle.caching, force: force) }
        )
    }

    func setCacheLevel(_ level: CacheLevel) async {
        let previous = cacheLevel
        await change(.cacheLevel, to: level) { [self] in
            cacheLevel = $0
        } notice: {
            DangerousOperationMessage.changeNotice(resource: "Cache level", from: previous?.title, to: $0.title)
        }
    }

    func setBrowserCacheTTL(_ seconds: Int) async {
        let previous = browserCacheTTL
        await change(.browserCacheTTL, to: seconds) { [self] in
            browserCacheTTL = $0
        } notice: {
            DangerousOperationMessage.changeNotice(
                resource: "Browser cache TTL",
                from: previous.map(BrowserCacheTTL.title(for:)),
                to: BrowserCacheTTL.title(for: $0)
            )
        }
    }

    // MARK: - Helpers

    /// Runs loads at the same time. Each one records its own failure.
    private func loadTogether(_ loads: (@MainActor @Sendable () async -> Void)...) async {
        await withTaskGroup { tasks in
            for load in loads {
                tasks.addTask { await load() }
            }
        }
    }

    private func load<Value: ZoneSettingValue>(
        _ setting: ZoneSetting<Value>,
        force: Bool,
        apply: @escaping (Value?) -> Void
    ) async {
        await load(.setting(setting.id), force: force, fetch: { api, zoneID in
            try await api.fetchSetting(setting, zoneID: zoneID)
        }, apply: apply)
    }

    private func load<Value: Sendable>(
        _ resource: Resource,
        force: Bool,
        fetch: @escaping (CloudflareAPI, String) async throws -> Value,
        apply: @escaping (Value) -> Void
    ) async {
        await workspace.performLoad {
            try await workspace.loadZoneResource(resource, with: loader, force: force, fetch: fetch, apply: apply)
        }
    }

    private func change<Value: ZoneSettingValue>(
        _ setting: ZoneSetting<Value>,
        to value: Value,
        apply: (Value) -> Void,
        notice: (Value) -> String
    ) async {
        await change({ api, zoneID in
            try await api.updateSetting(setting, to: value, zoneID: zoneID)
        }, apply: apply, notice: notice)
    }

    private func change<Value: Sendable>(
        _ request: (CloudflareAPI, String) async throws -> Value,
        apply: (Value) -> Void,
        notice: (Value) -> String
    ) async {
        await workspace.perform {
            let value = try await loader.track {
                try await workspace.changeZone(request, apply: apply)
            }
            workspace.notify(notice(value))
        }
    }
}

private extension HSTSSettings {
    var summary: String {
        enabled ? "Enabled, max-age \(maxAge)" : "Disabled"
    }
}

private extension CloudflareAPIError {
    nonisolated var isUndefinedZoneSetting: Bool {
        switch self {
        case .httpStatus(400, let message), .api(let message):
            message.localizedCaseInsensitiveContains("Undefined zone setting")
        default:
            false
        }
    }
}
