import Foundation

nonisolated struct PagesDeploymentLogs: Decodable, Sendable {
    nonisolated struct Line: Identifiable, Sendable {
        let id: Int
        let text: String
        let timestamp: Date?
    }

    private struct Entry: Decodable {
        let line: String
        let ts: Date?
    }

    enum CodingKeys: String, CodingKey {
        case data, total
    }

    let lines: [Line]
    let total: Int

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let entries = try container.decodeIfPresent([Entry].self, forKey: .data) ?? []
        // Lines repeat, and many are empty, so only their position identifies them.
        lines = entries.enumerated().map { Line(id: $0.offset, text: $0.element.line, timestamp: $0.element.ts) }
        total = try container.decodeIfPresent(Int.self, forKey: .total) ?? entries.count
    }
}
