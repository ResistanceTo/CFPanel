import Foundation

nonisolated struct KVNamespace: Identifiable, Hashable, Decodable, Sendable {
    let id: String
    let title: String
    let supportsURLEncoding: Bool?

    enum CodingKeys: String, CodingKey {
        case id, title
        case supportsURLEncoding = "supports_url_encoding"
    }
}

nonisolated struct KVKey: Identifiable, Hashable, Decodable, Sendable {
    let name: String
    let expiration: Int?
    let metadata: JSONValue?

    var id: String { name }

    var expirationDate: Date? {
        expiration.map { Date(timeIntervalSince1970: TimeInterval($0)) }
    }

    var metadataSummary: String? {
        guard let metadata, metadata != .null else { return nil }
        return metadata.inlineSummary?.nonEmpty ?? "Metadata configured"
    }
}

nonisolated struct KVKeyPage: Sendable {
    var keys: [KVKey]
    var nextCursor: String?
}

nonisolated enum KVExpiration: Equatable, Sendable {
    case date(Date)
    case ttl(seconds: Int)

    var queryItem: URLQueryItem {
        switch self {
        case .date(let date):
            URLQueryItem(name: "expiration", value: String(Int(date.timeIntervalSince1970)))
        case .ttl(let seconds):
            URLQueryItem(name: "expiration_ttl", value: String(seconds))
        }
    }
}

nonisolated struct KVValueSnapshot: Hashable, Sendable {
    static let previewByteLimit = 256 * 1024

    let value: String
    let isTruncated: Bool
    let isBinary: Bool
    let expiration: Date?
    let metadata: JSONValue?
    let contentType: String?
    let byteCount: Int

    init(data: Data, metadata: JSONValue?, contentType: String?, expiration: Date?) {
        let text = Self.previewText(from: data)
        value = text ?? "<binary payload: \(data.count) bytes>"
        isTruncated = data.count > Self.previewByteLimit
        isBinary = text == nil
        byteCount = data.count
        self.expiration = expiration
        self.metadata = metadata == .null ? nil : metadata
        self.contentType = contentType
    }

    /// Only a complete text value can be edited without losing data.
    var isEditable: Bool {
        isBinary == false && isTruncated == false
    }

    var previewTitle: String {
        if isBinary {
            return "Binary payload"
        }
        return isTruncated ? "Preview limited to \(Self.previewByteLimit / 1024) KB" : "Full value"
    }

    /// Cutting at a fixed size can split the last character, which must not make text look binary.
    private static func previewText(from data: Data) -> String? {
        guard data.count > previewByteLimit else {
            return String(data: data, encoding: .utf8)
        }
        for droppedBytes in 0 ... 3 {
            if let text = String(data: data.prefix(previewByteLimit - droppedBytes), encoding: .utf8) {
                return text
            }
        }
        return nil
    }
}

nonisolated struct KVBulkWriteEntry: Hashable, Codable, Sendable {
    let key: String
    let value: String
    let expiration: Int?
    let expirationTTL: Int?
    let metadata: JSONValue?

    enum CodingKeys: String, CodingKey {
        case key, value, expiration, metadata
        case expirationTTL = "expiration_ttl"
    }
}

nonisolated struct KVBulkResult: Decodable, Sendable {
    let successfulKeyCount: Int?
    let unsuccessfulKeys: [String]?

    enum CodingKeys: String, CodingKey {
        case successfulKeyCount = "successful_key_count"
        case unsuccessfulKeys = "unsuccessful_keys"
    }
}
