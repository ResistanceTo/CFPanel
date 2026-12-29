import Foundation

nonisolated struct DNSRecord: Identifiable, Hashable, Decodable, Sendable {
    let id: String
    let name: String
    let type: String
    let content: String?
    let ttl: Int
    let proxied: Bool?
    let priority: Int?
    let comment: String?
    let data: JSONValue?
    let modifiedOn: Date?
    let rawValue: JSONValue

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        id = try container.decode(String.self, forKey: "id")
        name = try container.decode(String.self, forKey: "name")
        type = try container.decode(String.self, forKey: "type").uppercased()
        content = try container.decodeIfPresent(String.self, forKey: "content")
        ttl = try container.decodeIfPresent(Int.self, forKey: "ttl") ?? 1
        proxied = try container.decodeIfPresent(Bool.self, forKey: "proxied")
        priority = try container.decodeIfPresent(Int.self, forKey: "priority")
        comment = try container.decodeIfPresent(String.self, forKey: "comment")
        data = try container.decodeIfPresent(JSONValue.self, forKey: "data")
        modifiedOn = try container.decodeIfPresent(Date.self, forKey: "modified_on")
        rawValue = try JSONValue(from: decoder)
    }

    /// Nil for types the editor does not support. Those are shown as raw JSON.
    var supportedType: SupportedDNSRecordType? {
        SupportedDNSRecordType(rawValue: type)
    }

    var isWebRecord: Bool {
        supportedType?.supportsProxied == true
    }

    var isDNSOnlyWebRecord: Bool {
        isWebRecord && proxied == false
    }

    var isWildcard: Bool {
        name == "*" || name.hasPrefix("*.")
    }

    var needsAttention: Bool {
        supportedType == nil || isDNSOnlyWebRecord || isWildcard
    }

    var attentionReasons: [String] {
        var reasons: [String] = []
        if isDNSOnlyWebRecord {
            reasons.append("Web-facing record is DNS only")
        }
        if isWildcard {
            reasons.append("Wildcard record can affect broad hostname ranges")
        }
        if supportedType == nil {
            reasons.append("Record uses raw JSON fallback in this client")
        }
        return reasons
    }

    var proxyStatusTitle: String {
        guard isWebRecord else { return "Not Applicable" }
        return proxied == true ? "Proxied" : "DNS Only"
    }

    var summary: String {
        content?.nonEmpty ?? dataSummary ?? "Unsupported payload"
    }

    /// Structured record fields as editable text. Numbers must not be grouped: "5,060" is not a port.
    var dataValues: [String: String] {
        (data?.objectValue ?? [:]).compactMapValues { value in
            switch value {
            case .array, .object: value.prettyPrintedString
            default: value.inlineSummary
            }
        }
    }

    private var dataSummary: String? {
        dataValues
            .filter { $0.value.isEmpty == false }
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: "  ·  ")
            .nonEmpty
    }

    /// The record as Cloudflare's scan review expects it back, without the read-only fields.
    var scanReviewPayload: JSONValue {
        let readOnlyKeys: Set<String> = [
            "id",
            "created_on",
            "modified_on",
            "comment_modified_on",
            "tags_modified_on",
            "meta",
            "proxiable",
            "locked",
            "zone_id",
            "zone_name"
        ]
        return .object((rawValue.objectValue ?? [:]).filter { readOnlyKeys.contains($0.key) == false })
    }
}

nonisolated struct DNSRecordDraft: Identifiable, Hashable, Sendable {
    let id = UUID()
    var recordID: String?
    var type: SupportedDNSRecordType = .a
    var name = ""
    var content = ""
    var ttl = 1
    var proxied = false
    var priority: Int?
    var comment = ""
    var data: [String: String] = [:]

    /// Fields the editor does not show. Updates replace the whole record, so they are sent back as is.
    private var preservedFields: [String: JSONValue] = [:]

    init() {}

    init(record: DNSRecord) {
        recordID = record.id
        type = record.supportedType ?? .a
        name = record.name
        content = record.content ?? ""
        ttl = record.ttl
        proxied = record.proxied ?? false
        priority = record.priority
        comment = record.comment ?? ""
        data = record.dataValues

        if case .array(let tags)? = record.rawValue["tags"], tags.isEmpty == false {
            preservedFields["tags"] = .array(tags)
        }
        if case .object(let settings)? = record.rawValue["settings"], settings.isEmpty == false {
            preservedFields["settings"] = .object(settings)
        }
    }

    var validationError: String? {
        if name.trimmed.isEmpty {
            return "Record name is required."
        }

        if type.supportsPriority, let priority, priority < 0 {
            return "Priority must be zero or greater."
        }

        guard type.usesStructuredData else {
            return content.trimmed.isEmpty ? "Record content is required." : nil
        }

        for field in type.dataFields {
            let value = data[field.key]?.trimmed ?? ""
            if value.isEmpty {
                if field.isRequired {
                    return "\(String(localized: field.title)) is required."
                }
            } else if field.valueKind == .integer, Int(value) == nil {
                return "\(String(localized: field.title)) must be a number."
            }
        }
        return nil
    }

    var requestPayload: JSONValue {
        var payload = preservedFields
        payload["type"] = .string(type.rawValue)
        payload["name"] = .string(name.trimmed)
        payload["ttl"] = .number(Double(max(ttl, 1)))

        if type.usesStructuredData {
            payload["data"] = .object(structuredData)
        } else {
            payload["content"] = .string(content.trimmed)
        }
        if type.supportsPriority {
            payload["priority"] = .number(Double(priority ?? 10))
        }
        if type.supportsProxied {
            payload["proxied"] = .bool(proxied)
        }
        if let comment = comment.trimmed.nonEmpty {
            payload["comment"] = .string(comment)
        }
        return .object(payload)
    }

    private var structuredData: [String: JSONValue] {
        type.dataFields.reduce(into: [:]) { result, field in
            guard let value = data[field.key]?.trimmed.nonEmpty else { return }
            switch field.valueKind {
            case .string:
                result[field.key] = .string(value)
            case .integer:
                result[field.key] = Int(value).map { .number(Double($0)) }
            }
        }
    }
}

nonisolated struct DNSImportResult: Decodable, Sendable {
    let recordsAdded: Int
    let recordsParsed: Int

    enum CodingKeys: String, CodingKey {
        case recordsAdded = "recs_added"
        case recordsParsed = "total_records_parsed"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        recordsAdded = try container.decodeIfPresent(Int.self, forKey: .recordsAdded) ?? 0
        recordsParsed = try container.decodeIfPresent(Int.self, forKey: .recordsParsed) ?? 0
    }
}
