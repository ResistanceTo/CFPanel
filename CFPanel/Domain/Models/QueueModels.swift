import Foundation

nonisolated struct CloudflareQueue: Identifiable, Hashable, Decodable, Sendable {
    let id: String
    let name: String
    let createdOn: Date?
    let modifiedOn: Date?
    let producers: [Producer]
    let consumers: [Consumer]
    let deliveryDelay: Int
    let messageRetentionPeriod: Int?
    let rawValue: JSONValue

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        id = try container.decode(String.self, forKey: "queue_id")
        name = try container.decodeIfPresent(String.self, forKey: "queue_name") ?? "Unnamed Queue"
        createdOn = try container.decodeIfPresent(Date.self, forKey: "created_on")
        modifiedOn = try container.decodeIfPresent(Date.self, forKey: "modified_on")
        producers = try container.decodeIfPresent([Producer].self, forKey: "producers") ?? []
        consumers = try container.decodeIfPresent([Consumer].self, forKey: "consumers") ?? []

        rawValue = try JSONValue(from: decoder)
        deliveryDelay = rawValue["settings"]?["delivery_delay"]?.intValue ?? 0
        messageRetentionPeriod = rawValue["settings"]?["message_retention_period"]?.intValue
    }

    var delayTitle: String {
        deliveryDelay == 0 ? "None" : "\(deliveryDelay)s"
    }

    var retentionTitle: String {
        guard let seconds = messageRetentionPeriod else { return "Default" }
        if seconds % 3600 == 0 {
            return "\(seconds / 3600)h"
        }
        return seconds % 60 == 0 ? "\(seconds / 60)m" : "\(seconds)s"
    }

    /// A Worker that sends to the queue, or an R2 bucket that notifies it.
    nonisolated struct Producer: Hashable, Decodable, Sendable {
        let type: String?
        let script: String?
        let bucketName: String?

        enum CodingKeys: String, CodingKey {
            case type, script
            case bucketName = "bucket_name"
        }

        var title: String {
            script?.nonEmpty ?? bucketName?.nonEmpty ?? "Producer"
        }
    }

    nonisolated struct Consumer: Hashable, Decodable, Sendable {
        nonisolated struct Settings: Hashable, Decodable, Sendable {
            let batchSize: Int?
            let maxRetries: Int?
            let maxWaitTimeMilliseconds: Int?

            enum CodingKeys: String, CodingKey {
                case batchSize = "batch_size"
                case maxRetries = "max_retries"
                case maxWaitTimeMilliseconds = "max_wait_time_ms"
            }
        }

        let type: String?
        let scriptName: String?
        let deadLetterQueue: String?
        let settings: Settings?

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: AnyCodingKey.self)
            type = try container.decodeIfPresent(String.self, forKey: "type")
            // The API reference says `script_name`, and older responses used `script`.
            scriptName = try container.decodeIfPresent(String.self, forKey: "script_name")
                ?? container.decodeIfPresent(String.self, forKey: "script")
            deadLetterQueue = try container.decodeIfPresent(String.self, forKey: "dead_letter_queue")
            settings = try container.decodeIfPresent(Settings.self, forKey: "settings")
        }

        var title: String {
            scriptName?.nonEmpty ?? type?.nonEmpty?.humanized ?? "Consumer"
        }

        var typeTitle: String {
            type?.nonEmpty?.humanized ?? "Unknown"
        }

        var details: String {
            [
                settings?.maxWaitTimeMilliseconds.map { "\($0 / 1000)s timeout" },
                settings?.maxRetries.map { "\($0) retries" },
                deadLetterQueue?.nonEmpty.map { "DLQ \($0)" }
            ]
            .compactMap(\.self)
            .joined(separator: "  ·  ")
        }
    }
}
