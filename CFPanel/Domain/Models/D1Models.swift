import Foundation

nonisolated struct D1Database: Identifiable, Hashable, Decodable, Sendable {
    let id: String
    let name: String
    let createdAt: Date?
    let version: String?
    let tableCount: Int?
    let fileSize: Int64?
    let region: String?
    let rawValue: JSONValue

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        id = try container.decode(String.self, forKey: "uuid")
        name = try container.decode(String.self, forKey: "name")
        createdAt = try container.decodeIfPresent(Date.self, forKey: "created_at")
        version = try container.decodeIfPresent(String.self, forKey: "version")
        tableCount = try container.decodeIfPresent(Int.self, forKey: "num_tables")
        fileSize = try container.decodeIfPresent(Int64.self, forKey: "file_size")
        region = try container.decodeIfPresent(String.self, forKey: "running_in_region")
        rawValue = try JSONValue(from: decoder)
    }

    var versionTitle: String {
        version?.nonEmpty ?? "Unknown"
    }

    var regionTitle: String {
        region?.nonEmpty?.localizedUppercase ?? "Auto"
    }
}
