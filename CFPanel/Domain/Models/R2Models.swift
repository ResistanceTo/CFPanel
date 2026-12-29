import Foundation

nonisolated struct R2BucketPage: Decodable, Sendable {
    let buckets: [R2Bucket]
}

nonisolated struct R2Bucket: Identifiable, Hashable, Decodable, Sendable {
    let name: String
    let creationDate: Date?
    let location: String?
    let storageClass: String?
    let jurisdiction: String?
    let rawValue: JSONValue

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        name = try container.decode(String.self, forKey: "name")
        creationDate = try container.decodeIfPresent(Date.self, forKey: "creation_date")
        location = try container.decodeIfPresent(String.self, forKey: "location")
        storageClass = try container.decodeIfPresent(String.self, forKey: "storage_class")
        jurisdiction = try container.decodeIfPresent(String.self, forKey: "jurisdiction")
        rawValue = try JSONValue(from: decoder)
    }

    var id: String { name }

    var locationTitle: String {
        location?.nonEmpty?.localizedUppercase ?? "Default"
    }

    var storageClassTitle: String {
        storageClass?.nonEmpty?.humanized ?? "Standard"
    }

    var jurisdictionTitle: String? {
        jurisdiction?.nonEmpty?.localizedUppercase
    }
}
