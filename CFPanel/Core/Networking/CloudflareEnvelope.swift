import Foundation

nonisolated enum CloudflareAPIError: LocalizedError, Equatable {
    case missingToken
    case invalidRequest
    case invalidResponse
    case unauthorized
    case rateLimited
    case api(String)
    case httpStatus(Int, String)
    case decoding
    case graphQL(String)

    var errorDescription: String? {
        switch self {
        case .missingToken:
            "Please add a Cloudflare API token first."
        case .invalidRequest:
            "The Cloudflare request could not be created."
        case .invalidResponse:
            "Cloudflare returned an invalid response."
        case .unauthorized:
            "Cloudflare did not accept your authorization for this request. Check the token's permissions or sign in again."
        case .rateLimited:
            "Cloudflare rate limited this request. Please retry in a moment."
        case .api(let message), .graphQL(let message):
            message
        case .httpStatus(let code, let message):
            "HTTP \(code): \(message)"
        case .decoding:
            "Cloudflare returned data in a format CFPanel does not recognize. Check for an app update."
        }
    }
}

nonisolated struct CloudflareEnvelope<Result: Decodable>: Decodable {
    let success: Bool
    let errors: [CloudflareMessage]?
    let messages: [CloudflareMessage]?
    let result: Result?
    let resultInfo: CloudflareResultInfo?

    enum CodingKeys: String, CodingKey {
        case success, errors, messages, result
        case resultInfo = "result_info"
    }

    var failureMessage: String {
        let diagnostics = ((errors ?? []) + (messages ?? []))
            .map(\.diagnosticText)
            .filter { $0.isEmpty == false }
        return diagnostics.isEmpty ? "Cloudflare returned an empty response." : diagnostics.joined(separator: "\n")
    }
}

extension CloudflareEnvelope: Sendable where Result: Sendable {}

nonisolated struct CloudflareMessage: Decodable, Sendable {
    let code: Int?
    let message: String

    enum CodingKeys: String, CodingKey {
        case code, message
    }

    var diagnosticText: String {
        code.map { "[\($0)] \(message)" } ?? message
    }

    /// Most products return objects, but some (Queues) return plain strings.
    init(from decoder: Decoder) throws {
        if let text = try? decoder.singleValueContainer().decode(String.self) {
            code = nil
            message = text
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = try container.decodeIfPresent(Int.self, forKey: .code)
        message = try container.decodeIfPresent(String.self, forKey: .message) ?? ""
    }
}

nonisolated struct CloudflareResultInfo: Decodable, Sendable {
    let perPage: Int?
    let totalCount: Int?
    let cursor: String?
    let cursors: Cursors?

    nonisolated struct Cursors: Decodable, Sendable {
        let after: String?
    }

    enum CodingKeys: String, CodingKey {
        case cursor, cursors
        case perPage = "per_page"
        case totalCount = "total_count"
    }

    var nextCursor: String? {
        let next = cursor ?? cursors?.after
        return next?.isEmpty == false ? next : nil
    }
}

/// Decodes any `result`, for calls where only success matters.
nonisolated struct IgnoredResult: Decodable, Sendable {
    init(from decoder: Decoder) throws {}
}
