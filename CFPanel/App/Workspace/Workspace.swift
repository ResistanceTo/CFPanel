import Foundation
import Observation

/// The signed-in Cloudflare account.
struct AccountSession: Equatable {
    let id: CloudflareAPI.SessionID
    let accountID: String
    let method: AuthenticationMethod
    let oauthAccountName: String?
    let oauthGrantedScopes: [String]
    var tokenVerification: TokenVerification
}

/// A feature that keeps Cloudflare data in memory and must drop it when the data no longer applies.
protocol WorkspaceScoped: AnyObject {
    /// The selected zone changed, or the session ended.
    func resetZoneState()
    /// The session ended.
    func resetAccountState()
}

extension WorkspaceScoped {
    func resetZoneState() {}
    func resetAccountState() {}
}

/// The account and zone the user is working in, and the rules for changing them safely.
///
/// Every request is tied to the zone and session it started with. When the user switches zones or signs
/// out before it returns, the result is dropped instead of appearing under the wrong site.
@Observable
final class Workspace {
    private struct Scope: Equatable {
        let sessionID: CloudflareAPI.SessionID
        let zoneRevision: Int
    }

    private struct WeakMember {
        weak var value: (any WorkspaceScoped)?
    }

    private(set) var session: AccountSession?
    private(set) var zones: [CloudflareZone] = []
    private(set) var selectedZoneID: String?
    private(set) var lastRefreshAt: Date?

    @ObservationIgnored let api: CloudflareAPI
    @ObservationIgnored private let shell: AppShellActions
    @ObservationIgnored private var zoneRevision = 0
    @ObservationIgnored private var members: [WeakMember] = []

    /// Called when Cloudflare answers 401. Returns whether that ended the session.
    @ObservationIgnored var onUnauthorized: (() async -> Bool)?

    init(api: CloudflareAPI, shell: AppShellActions) {
        self.api = api
        self.shell = shell
    }

    var accountID: String? {
        session?.accountID
    }

    var tokenVerification: TokenVerification? {
        session?.tokenVerification
    }

    var selectedZone: CloudflareZone? {
        zones.first { $0.id == selectedZoneID }
    }

    func register(_ members: any WorkspaceScoped...) {
        self.members += members.map(WeakMember.init(value:))
    }

    // MARK: - Session

    func begin(_ session: AccountSession) {
        end()
        self.session = session
    }

    func end() {
        session = nil
        zones = []
        selectedZoneID = nil
        resetZoneState()
        members.forEach { $0.value?.resetAccountState() }
    }

    // MARK: - Zones

    /// Verifies the token again and reloads the zone list.
    func refresh(preferredZoneID: String) async {
        await perform {
            if let session, session.method == .accountToken {
                let verification = try await api.verifyToken(accountID: session.accountID)
                guard self.session?.id == session.id else { return }
                self.session?.tokenVerification = verification
            }
            try await loadZones(preferredZoneID: preferredZoneID)
        }
    }

    func loadZones(preferredZoneID: String) async throws {
        guard let sessionID = session?.id else { return }
        let zones = try await api.listZones().sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        guard session?.id == sessionID else { return }

        self.zones = zones
        // Keep the user's zone, even if they switched while the list was loading.
        if selectedZone == nil {
            selectZone(zones.contains { $0.id == preferredZoneID } ? preferredZoneID : zones.first?.id)
        }
    }

    func selectZone(_ zoneID: String?) {
        guard zoneID != selectedZoneID else { return }
        guard zoneID == nil || zones.contains(where: { $0.id == zoneID }) else { return }
        selectedZoneID = zoneID
        resetZoneState()
    }

    private func resetZoneState() {
        zoneRevision += 1
        lastRefreshAt = nil
        members.removeAll { $0.value == nil }
        members.forEach { $0.value?.resetZoneState() }
    }

    // MARK: - Requests

    func requireZoneID() throws -> String {
        guard let selectedZoneID else {
            throw CloudflareAPIError.api("Select an active site first.")
        }
        return selectedZoneID
    }

    func requireAccountID() throws -> String {
        guard let accountID else {
            throw CloudflareAPIError.api("Sign in to a Cloudflare account first.")
        }
        return accountID
    }

    /// Loads something that belongs to the selected zone. Does nothing without one.
    func loadZoneResource<Key: Hashable, Value: Sendable>(
        _ key: Key,
        with loader: ResourceLoader<Key>,
        force: Bool,
        fetch: @escaping (CloudflareAPI, String) async throws -> Value,
        apply: @escaping (Value) -> Void
    ) async throws {
        guard let zoneID = selectedZoneID, let scope else { return }
        try await loader.load(key, force: force) { [self] in
            let value = try await fetch(api, zoneID)
            try requireCurrent(scope)
            apply(value)
            lastRefreshAt = Date()
        }
    }

    /// Loads something that belongs to the account and survives switching zones.
    func loadAccountResource<Key: Hashable, Value: Sendable>(
        _ key: Key,
        with loader: ResourceLoader<Key>,
        force: Bool,
        fetch: @escaping (CloudflareAPI, String) async throws -> Value,
        apply: @escaping (Value) -> Void
    ) async throws {
        guard let session else { return }
        try await loader.load(key, force: force) { [self] in
            let value = try await fetch(api, session.accountID)
            guard self.session?.id == session.id else { throw CancellationError() }
            apply(value)
            lastRefreshAt = Date()
        }
    }

    /// Changes something in the selected zone. The change always reaches Cloudflare, but `apply` only runs
    /// while the user is still on that zone.
    @discardableResult
    func changeZone<Value: Sendable>(
        _ change: (CloudflareAPI, String) async throws -> Value,
        apply: (Value) -> Void
    ) async throws -> Value {
        let zoneID = try requireZoneID()
        let scope = scope
        let value = try await change(api, zoneID)
        if scope == self.scope {
            apply(value)
        }
        return value
    }

    /// Runs a user action and reports its failure.
    func perform(_ action: () async throws -> Void) async {
        do {
            try await action()
        } catch {
            if await endsSession(error) == false {
                shell.presentError(error)
            }
        }
    }

    /// Runs an automatic load. Failures do not interrupt the user with an alert: the screen shows them from
    /// `ResourceLoader.failures`.
    func performLoad(_ load: () async throws -> Void) async {
        do {
            try await load()
        } catch {
            if await endsSession(error) == false {
                shell.logFailure(error)
            }
        }
    }

    private func endsSession(_ error: any Error) async -> Bool {
        guard case CloudflareAPIError.unauthorized = error, let onUnauthorized else { return false }
        return await onUnauthorized()
    }

    func notify(_ message: String) {
        shell.presentNotice(message)
    }

    private var scope: Scope? {
        session.map { Scope(sessionID: $0.id, zoneRevision: zoneRevision) }
    }

    private func requireCurrent(_ scope: Scope) throws {
        guard scope == self.scope else { throw CancellationError() }
    }
}
