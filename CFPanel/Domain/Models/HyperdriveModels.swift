import Foundation

nonisolated struct HyperdriveConfig: Identifiable, Hashable, Decodable, Sendable {
    let id: String
    let name: String
    let createdOn: Date?
    let modifiedOn: Date?
    let originConnectionLimit: Int?
    let rawValue: JSONValue

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        id = try container.decode(String.self, forKey: "id")
        name = try container.decode(String.self, forKey: "name")
        createdOn = try container.decodeIfPresent(Date.self, forKey: "created_on")
        modifiedOn = try container.decodeIfPresent(Date.self, forKey: "modified_on")
        originConnectionLimit = try container.decodeIfPresent(Int.self, forKey: "origin_connection_limit")
        rawValue = try JSONValue(from: decoder)
    }

    private var origin: JSONValue? { rawValue["origin"] }
    private var caching: JSONValue? { rawValue["caching"] }

    var host: String? { origin?["host"]?.stringValue }
    var port: Int? { origin?["port"]?.intValue }
    var database: String? { origin?["database"]?.stringValue }
    var user: String? { origin?["user"]?.stringValue }
    var scheme: String? { origin?["scheme"]?.stringValue }
    var mTLS: JSONValue? { rawValue["mtls"].flatMap { $0 == .null ? nil : $0 } }

    var usesAccessProtectedOrigin: Bool {
        origin?["access_client_id"]?.stringValue?.isEmpty == false
    }

    var cachingSummary: String {
        guard let caching, caching != .null else { return "Caching unavailable" }
        if caching["disabled"]?.boolValue == true {
            return "Caching disabled"
        }

        return [
            caching["max_age"]?.intValue.map { "max_age \($0)s" },
            caching["stale_while_revalidate"]?.intValue.map { "swr \($0)s" }
        ]
        .compactMap(\.self)
        .joined(separator: "  ·  ")
        .nonEmpty ?? "Caching enabled"
    }

    var originSummary: String {
        let address = [host, port.map(String.init)].compactMap(\.self).joined(separator: ":")
        return [address.nonEmpty, database, scheme]
            .compactMap(\.self)
            .joined(separator: "  ·  ")
            .nonEmpty ?? "Origin unavailable"
    }
}
