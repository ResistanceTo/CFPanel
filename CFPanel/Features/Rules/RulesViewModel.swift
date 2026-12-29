import Foundation
import Observation

@Observable
final class RulesViewModel: WorkspaceScoped {
    private var states: [CloudflareRulesetPhase: RulesPhaseState] = [:]

    @ObservationIgnored private let workspace: Workspace
    private let loader = ResourceLoader<CloudflareRulesetPhase>()

    init(workspace: Workspace) {
        self.workspace = workspace
        workspace.register(self)
    }

    var isRefreshing: Bool {
        loader.isActive
    }

    /// Phases that finished loading, including the ones that failed.
    var loadedPhaseCount: Int {
        states.count
    }

    func state(for phase: CloudflareRulesetPhase) -> RulesPhaseState {
        states[phase] ?? .notLoaded
    }

    func resetZoneState() {
        loader.reset()
        states = [:]
    }

    func loadPhase(_ phase: CloudflareRulesetPhase, force: Bool = false) async {
        do {
            try await workspace.loadZoneResource(phase, with: loader, force: force) { api, zoneID in
                try await api.fetchEntryPointRuleset(zoneID: zoneID, phase: phase)
            } apply: { [self] in
                states[phase] = .loaded($0)
            }
        } catch {
            if error.isCancellation == false {
                states[phase] = .failed(error.localizedDescription)
            }
        }
    }

    func loadRuleset(id: String) async throws -> CloudflareRuleset {
        try await workspace.api.fetchRuleset(zoneID: workspace.requireZoneID(), rulesetID: id)
    }

    /// Returns the rule as Cloudflare stored it.
    func setEnabled(
        _ enabled: Bool,
        rule: CloudflareRule,
        rulesetID: String,
        phase: CloudflareRulesetPhase
    ) async throws -> CloudflareRule {
        let ruleset = try await loader.track {
            try await workspace.changeZone { api, zoneID in
                try await api.updateRule(
                    zoneID: zoneID,
                    rulesetID: rulesetID,
                    ruleID: rule.id,
                    payload: rule.updatePayload(enabled: enabled)
                )
            } apply: {
                states[phase] = .loaded($0)
            }
        }
        guard let updatedRule = ruleset.rules.first(where: { $0.id == rule.id }) else {
            throw CloudflareAPIError.api("Cloudflare updated the ruleset, but the modified rule was not returned.")
        }
        return updatedRule
    }

    func delete(_ rule: CloudflareRule, rulesetID: String, phase: CloudflareRulesetPhase) async throws {
        try await loader.track {
            try await workspace.changeZone { api, zoneID in
                try await api.deleteRule(zoneID: zoneID, rulesetID: rulesetID, ruleID: rule.id)
            } apply: {
                if let ruleset = state(for: phase).ruleset {
                    states[phase] = .loaded(ruleset.removingRule(id: rule.id))
                }
            }
        }
    }
}
