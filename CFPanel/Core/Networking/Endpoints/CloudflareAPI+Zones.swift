import Foundation

extension CloudflareAPI {
    func listZones() async throws -> [CloudflareZone] {
        try await fetchAll(Endpoint(["zones"]), .pages(of: 50))
    }

    func fetchZoneDetails(zoneID: String) async throws -> CloudflareZoneDetails {
        try await fetch(.zone(zoneID))
    }

    func updateZonePaused(zoneID: String, paused: Bool) async throws -> CloudflareZoneDetails {
        try await send(.patch, .zone(zoneID), body: .json(["paused": paused]))
    }

    func fetchDNSSettings(zoneID: String) async throws -> ZoneDNSSettings {
        try await fetch(.zone(zoneID, "dns_settings"))
    }

    // MARK: - Zone settings

    /// Reads one entry of `/zones/{id}/settings`. Nil when Cloudflare returns a value the app does not know.
    func fetchSetting<Value: ZoneSettingValue>(_ setting: ZoneSetting<Value>, zoneID: String) async throws -> Value? {
        let response: ZoneSettingResponse = try await fetch(.zone(zoneID, "settings", setting.id))
        return response.value.flatMap(Value.init(settingValue:))
    }

    func updateSetting<Value: ZoneSettingValue>(
        _ setting: ZoneSetting<Value>,
        to value: Value,
        zoneID: String
    ) async throws -> Value {
        let response: ZoneSettingResponse = try await send(
            .patch,
            .zone(zoneID, "settings", setting.id),
            body: .json(["value": value.settingValue])
        )
        return response.value.flatMap(Value.init(settingValue:)) ?? value
    }

    // MARK: - Cache purge

    func purgeEverything(zoneID: String) async throws {
        try await execute(.post, .zone(zoneID, "purge_cache"), body: .json(["purge_everything": true]))
    }

    func purge(urls: [String], zoneID: String) async throws {
        try await execute(.post, .zone(zoneID, "purge_cache"), body: .json(["files": urls]))
    }
}

nonisolated private struct ZoneSettingResponse: Decodable, Sendable {
    let value: JSONValue?
}
