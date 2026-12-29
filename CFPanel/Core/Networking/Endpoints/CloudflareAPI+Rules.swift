import Foundation

extension CloudflareAPI {
    /// Nil when the phase has no entry point ruleset yet.
    func fetchEntryPointRuleset(zoneID: String, phase: CloudflareRulesetPhase) async throws -> CloudflareRuleset? {
        do {
            return try await fetch(.zone(zoneID, "rulesets", "phases", phase.rawValue, "entrypoint"))
        } catch CloudflareAPIError.httpStatus(404, _) {
            return nil
        }
    }

    func fetchRuleset(zoneID: String, rulesetID: String) async throws -> CloudflareRuleset {
        try await fetch(.zone(zoneID, "rulesets", rulesetID))
    }

    func updateRule(
        zoneID: String,
        rulesetID: String,
        ruleID: String,
        payload: JSONValue
    ) async throws -> CloudflareRuleset {
        try await send(.patch, .zone(zoneID, "rulesets", rulesetID, "rules", ruleID), body: .json(payload))
    }

    func deleteRule(zoneID: String, rulesetID: String, ruleID: String) async throws {
        try await execute(.delete, .zone(zoneID, "rulesets", rulesetID, "rules", ruleID))
    }
}
