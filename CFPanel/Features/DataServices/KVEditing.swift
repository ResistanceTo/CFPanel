import Foundation

/// What the user typed to create or change a KV entry.
struct KVKeyDraft: Identifiable {
    enum ExpirationMode: CaseIterable, Identifiable {
        case none
        case ttl
        case absolute

        var id: Self { self }

        var title: String {
            switch self {
            case .none: "None"
            case .ttl: "TTL"
            case .absolute: "Date"
            }
        }
    }

    let id = UUID()
    /// Set when changing an existing entry, whose key must be kept exactly.
    let existingKey: String?
    var key = ""
    var value = ""
    var metadataText = ""
    var expirationMode = ExpirationMode.none
    var expirationDate = Date()
    var ttlText = ""

    init() {
        existingKey = nil
    }

    init(key: String, snapshot: KVValueSnapshot, expiration: Date?) {
        existingKey = key
        self.key = key
        value = snapshot.value
        metadataText = snapshot.metadata?.prettyPrintedString ?? ""
        if let expiration {
            expirationMode = .absolute
            expirationDate = expiration
        }
    }

    /// Checks the input against Cloudflare's limits.
    func validated() throws -> KVWrite {
        var metadata: JSONValue?
        if let text = metadataText.trimmed.nonEmpty {
            guard let decoded = try? JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)) else {
                throw CloudflareAPIError.api("Metadata must be valid JSON.")
            }
            metadata = decoded
        }

        let expiration: KVExpiration?
        switch expirationMode {
        case .none:
            expiration = nil
        case .absolute:
            expiration = .date(expirationDate)
        case .ttl:
            // Without this check, a typo would store the value without any expiration.
            guard let seconds = Int(ttlText.trimmed) else {
                throw CloudflareAPIError.api("Enter the KV expiration TTL as a number of seconds.")
            }
            expiration = .ttl(seconds: seconds)
        }

        let write = KVWrite(key: existingKey ?? key.trimmed, value: value, metadata: metadata, expiration: expiration)
        try write.validate()
        return write
    }
}

/// A KV write that respects Cloudflare's limits.
struct KVWrite: Equatable {
    private static let maxKeyBytes = 512
    private static let maxValueBytes = 25 * 1024 * 1024
    private static let maxMetadataBytes = 1_024
    private static let minimumLifetime = 60

    let key: String
    let value: String
    let metadata: JSONValue?
    let expiration: KVExpiration?

    fileprivate func validate(now: Date = Date()) throws {
        guard key.isEmpty == false else {
            throw CloudflareAPIError.api("KV key cannot be empty.")
        }
        guard key.utf8.count <= Self.maxKeyBytes else {
            throw CloudflareAPIError.api("KV key is longer than Cloudflare's 512-byte limit.")
        }
        guard value.utf8.count <= Self.maxValueBytes else {
            throw CloudflareAPIError.api("KV value is larger than Cloudflare's 25 MiB limit.")
        }
        if let metadata, try JSONEncoder().encode(metadata).count > Self.maxMetadataBytes {
            throw CloudflareAPIError.api("KV metadata is larger than Cloudflare's 1 KiB limit.")
        }

        switch expiration {
        case .ttl(let seconds) where seconds < Self.minimumLifetime:
            throw CloudflareAPIError.api("KV expiration TTL must be at least 60 seconds.")
        case .date(let date) where date.timeIntervalSince(now) < TimeInterval(Self.minimumLifetime):
            throw CloudflareAPIError.api("KV expiration must be at least 60 seconds from now.")
        default:
            break
        }
    }
}

enum KVBulkMode: Identifiable {
    case write
    case delete

    private static let maxEntries = 10_000
    private static let maxPayloadBytes = 100 * 1024 * 1024

    var id: Self { self }

    var title: String {
        switch self {
        case .write: "Bulk Write"
        case .delete: "Bulk Delete"
        }
    }

    var actionTitle: String {
        switch self {
        case .write: "Run"
        case .delete: "Delete"
        }
    }

    var helpText: String {
        switch self {
        case .write:
            #"Paste a JSON array like [{"key":"a","value":"1","metadata":{"env":"prod"}},{"key":"b","value":"2","expiration_ttl":3600}]."#
        case .delete:
            "Paste one key per line to remove them from the namespace."
        }
    }

    static func entries(from text: String) throws -> [KVBulkWriteEntry] {
        guard text.utf8.count <= maxPayloadBytes else {
            throw CloudflareAPIError.api("Bulk write payload is larger than Cloudflare's 100 MB request limit.")
        }
        guard let entries = try? JSONDecoder().decode([KVBulkWriteEntry].self, from: Data(text.utf8)) else {
            throw CloudflareAPIError.api("Bulk write payload must be a valid JSON array of KV entries.")
        }
        try checkCount(entries.count)

        for entry in entries {
            let expiration = entry.expirationTTL.map { KVExpiration.ttl(seconds: $0) }
                ?? entry.expiration.map { .date(Date(timeIntervalSince1970: TimeInterval($0))) }
            try KVWrite(key: entry.key, value: entry.value, metadata: entry.metadata, expiration: expiration)
                .validate()
        }
        return entries
    }

    static func keys(from text: String) throws -> [String] {
        let keys = text.trimmedLines
        try checkCount(keys.count)
        return keys
    }

    private static func checkCount(_ count: Int) throws {
        guard count > 0 else {
            throw CloudflareAPIError.api("Add at least one KV entry.")
        }
        guard count <= maxEntries else {
            throw CloudflareAPIError.api("A bulk operation can include at most 10,000 keys.")
        }
    }
}
