import Foundation

nonisolated struct VectorizeIndex: Identifiable, Hashable, Decodable, Sendable {
    let name: String
    let description: String?
    let createdOn: Date?
    let modifiedOn: Date?
    let rawValue: JSONValue

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        name = try container.decode(String.self, forKey: "name")
        description = try container.decodeIfPresent(String.self, forKey: "description")
        createdOn = try container.decodeIfPresent(Date.self, forKey: "created_on")
        modifiedOn = try container.decodeIfPresent(Date.self, forKey: "modified_on")
        rawValue = try JSONValue(from: decoder)
    }

    var id: String { name }

    private var config: JSONValue? {
        rawValue["config"]
    }

    var dimensions: Int? {
        config?["dimensions"]?.intValue
    }

    var metric: String? {
        config?["metric"]?.stringValue?.nonEmpty?.humanized
    }

    var preset: String? {
        config?["preset"]?.stringValue?.nonEmpty ?? config?["model"]?.stringValue?.nonEmpty
    }

    var configSummary: String {
        [dimensions.map { "\($0) dims" }, preset, metric]
            .compactMap(\.self)
            .joined(separator: "  ·  ")
            .nonEmpty ?? "Configuration unavailable"
    }
}

nonisolated struct VectorizeMetadataIndexList: Decodable, Sendable {
    let metadataIndexes: [VectorizeMetadataIndex]
}

nonisolated struct VectorizeMetadataIndex: Identifiable, Hashable, Decodable, Sendable {
    let propertyName: String
    let indexType: String?

    var id: String { propertyName }

    var typeTitle: String {
        indexType?.nonEmpty?.humanized ?? "Unknown"
    }
}
