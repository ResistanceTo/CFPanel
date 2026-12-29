import Foundation
import OSLog

/// The only way CFPanel talks to `api.cloudflare.com`. Endpoint groups live in `Endpoints/`.
actor CloudflareAPI {
    /// Identifies one sign-in. A request that outlives its session never retries with, or clears,
    /// the token of a later one.
    typealias SessionID = UUID

    /// Returns a usable OAuth access token, refreshing it first when it is about to expire.
    typealias AccessTokenProvider = @Sendable () async throws -> String?

    private struct Credential {
        let sessionID: SessionID
        var token: String
        let isRefreshable: Bool
    }

    static let baseURL = URL(string: "https://api.cloudflare.com/client/v4")!
    private static let logger = Logger(subsystem: "org.zhaohe.CFPanel", category: "CloudflareAPI")
    private static let maxPageCount = 100

    private let urlSession: URLSession
    private let retryPolicy: RetryPolicy
    private let accessTokenProvider: AccessTokenProvider?
    private let decoder: JSONDecoder
    private var credential: Credential?

    init(
        urlSession: URLSession = .cloudflare,
        retryPolicy: RetryPolicy = RetryPolicy(),
        accessTokenProvider: AccessTokenProvider? = nil
    ) {
        self.urlSession = urlSession
        self.retryPolicy = retryPolicy
        self.accessTokenProvider = accessTokenProvider
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = CloudflareDate.decodingStrategy
    }

    // MARK: - Session

    /// Starts using `token` for every request until the session ends or another one starts.
    func startSession(token: String, isRefreshable: Bool) -> SessionID {
        let sessionID = SessionID()
        credential = Credential(sessionID: sessionID, token: token, isRefreshable: isRefreshable)
        return sessionID
    }

    /// Forgets the token, unless a newer session has already replaced this one.
    func endSession(_ sessionID: SessionID) {
        guard credential?.sessionID == sessionID else { return }
        credential = nil
    }

    // MARK: - Requests

    func fetch<Response: Decodable>(_ endpoint: Endpoint) async throws -> Response {
        try await send(.get, endpoint, body: nil)
    }

    func send<Response: Decodable>(
        _ method: HTTPMethod,
        _ endpoint: Endpoint,
        body: RequestBody? = nil
    ) async throws -> Response {
        let envelope: CloudflareEnvelope<Response> = try await envelope(method, endpoint, body: body)
        guard let result = envelope.result else {
            throw CloudflareAPIError.api(envelope.failureMessage)
        }
        return result
    }

    /// Fetches a list that Cloudflare returns whole. Some products send `null` when it is empty.
    func fetchList<Item: Decodable>(_ endpoint: Endpoint) async throws -> [Item] {
        let envelope: CloudflareEnvelope<[Item]> = try await envelope(.get, endpoint)
        return envelope.result ?? []
    }

    /// Sends a change whose response carries nothing the app uses.
    func execute(_ method: HTTPMethod, _ endpoint: Endpoint, body: RequestBody? = nil) async throws {
        let _: CloudflareEnvelope<IgnoredResult> = try await envelope(method, endpoint, body: body)
    }

    /// Returns the envelope for callers that need `result_info` or accept a missing `result`.
    func envelope<Response: Decodable>(
        _ method: HTTPMethod = .get,
        _ endpoint: Endpoint,
        body: RequestBody? = nil
    ) async throws -> CloudflareEnvelope<Response> {
        let (data, _) = try await perform(method, endpoint, body: body)
        let envelope = try decode(CloudflareEnvelope<Response>.self, from: data)
        guard envelope.success else {
            throw CloudflareAPIError.api(envelope.failureMessage)
        }
        return envelope
    }

    /// Returns the raw body, for endpoints that do not use the JSON envelope.
    func fetchData(_ endpoint: Endpoint) async throws -> (Data, HTTPURLResponse) {
        try await perform(.get, endpoint, body: nil)
    }

    /// How a list endpoint splits its results. Lists that Cloudflare returns whole must use `fetchList`:
    /// they ignore `page` and would send the same items again for every page requested.
    enum Pagination {
        case pages(of: Int)
        case cursor(limit: Int)
    }

    func fetchAll<Item: Decodable>(_ endpoint: Endpoint, _ pagination: Pagination) async throws -> [Item] {
        try await fetchAll(endpoint, pagination) { (items: [Item]) in items }
    }

    func fetchAll<Page: Decodable, Item>(
        _ endpoint: Endpoint,
        _ pagination: Pagination,
        items: (Page) -> [Item]
    ) async throws -> [Item] {
        var collected: [Item] = []
        var query: [URLQueryItem]
        switch pagination {
        case .pages(let size):
            query = [URLQueryItem(name: "per_page", value: String(size)), URLQueryItem(name: "page", value: "1")]
        case .cursor(let limit):
            query = [URLQueryItem(name: "per_page", value: String(limit))]
        }

        for page in 1 ... Self.maxPageCount {
            let envelope: CloudflareEnvelope<Page> = try await envelope(.get, endpoint.setting(query: query))
            let pageItems = envelope.result.map(items) ?? []
            collected.append(contentsOf: pageItems)

            switch pagination {
            case .pages(let size):
                guard Self.isLastPage(
                    itemCount: pageItems.count,
                    collectedCount: collected.count,
                    requestedSize: size,
                    info: envelope.resultInfo
                ) == false else {
                    return collected
                }
                query[1].value = String(page + 1)
            case .cursor(let limit):
                guard let cursor = envelope.resultInfo?.nextCursor else { return collected }
                query = [
                    URLQueryItem(name: "per_page", value: String(limit)),
                    URLQueryItem(name: "cursor", value: cursor)
                ]
            }
        }

        throw CloudflareAPIError.api("Cloudflare returned more pages than CFPanel can load.")
    }

    func graphQL<Payload: Decodable & Sendable>(_ query: String, variables: [String: String]) async throws -> Payload {
        let body = try RequestBody.json(GraphQLRequest(query: query, variables: variables))
        let (data, _) = try await perform(.post, Endpoint(["graphql"]), body: body, isReadOnly: true)
        let response = try decode(GraphQLResponse<Payload>.self, from: data)

        if let error = response.errors?.first {
            throw CloudflareAPIError.graphQL(error.message)
        }
        guard let payload = response.data else {
            throw CloudflareAPIError.invalidResponse
        }
        return payload
    }

    // MARK: - Transport

    private func perform(
        _ method: HTTPMethod,
        _ endpoint: Endpoint,
        body: RequestBody?,
        isReadOnly: Bool? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        guard let sessionID = credential?.sessionID else {
            throw CloudflareAPIError.missingToken
        }

        let url = try endpoint.url(relativeTo: Self.baseURL)
        let isReadOnly = isReadOnly ?? (method == .get)
        var attempt = 1
        var didRefreshToken = false

        while true {
            guard let credential, credential.sessionID == sessionID else {
                throw CancellationError()
            }

            var request = URLRequest(url: url)
            request.httpMethod = method.rawValue
            request.setValue("Bearer \(credential.token)", forHTTPHeaderField: "Authorization")
            if let body {
                request.setValue(body.contentType, forHTTPHeaderField: "Content-Type")
                request.httpBody = body.data
            } else if method != .get {
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }

            let data: Data
            let response: HTTPURLResponse
            do {
                let (receivedData, receivedResponse) = try await urlSession.data(for: request)
                guard let httpResponse = receivedResponse as? HTTPURLResponse else {
                    throw CloudflareAPIError.invalidResponse
                }
                (data, response) = (receivedData, httpResponse)
            } catch {
                Self.logger.error(
                    "\(method.rawValue, privacy: .public) \(RequestRedactor.describe(url), privacy: .public) failed on attempt \(attempt): \(Self.describe(error), privacy: .public)"
                )
                guard let delay = retryPolicy.delay(after: error, attempt: attempt, isReadOnly: isReadOnly) else {
                    throw error
                }
                try await Task.sleep(for: delay)
                attempt += 1
                continue
            }

            Self.logger.debug(
                "\(method.rawValue, privacy: .public) \(RequestRedactor.describe(url), privacy: .public) -> \(response.statusCode) (\(data.count) bytes, attempt \(attempt))"
            )

            switch response.statusCode {
            case 200 ... 299:
                return (data, response)
            case 401:
                guard didRefreshToken == false, try await replaceRejectedToken(credential) else {
                    throw CloudflareAPIError.unauthorized
                }
                didRefreshToken = true
            default:
                guard let delay = retryPolicy.delay(
                    afterStatus: response.statusCode,
                    retryAfter: response.value(forHTTPHeaderField: "Retry-After"),
                    attempt: attempt,
                    isReadOnly: isReadOnly
                ) else {
                    throw error(forStatus: response.statusCode, data: data)
                }
                try await Task.sleep(for: delay)
                attempt += 1
            }
        }
    }

    /// Returns whether a different token is now available for the session that was rejected.
    private func replaceRejectedToken(_ rejected: Credential) async throws -> Bool {
        guard rejected.isRefreshable, let accessTokenProvider else { return false }

        if let current = credential, current.sessionID == rejected.sessionID, current.token != rejected.token {
            return true
        }

        guard let token = try await accessTokenProvider(), token != rejected.token else { return false }
        guard credential?.sessionID == rejected.sessionID else {
            // The user signed out while the refresh was in flight. Do not bring the session back.
            throw CancellationError()
        }
        credential?.token = token
        return true
    }

    private func error(forStatus statusCode: Int, data: Data) -> CloudflareAPIError {
        if statusCode == 429 {
            return .rateLimited
        }
        if let envelope = try? decoder.decode(CloudflareEnvelope<IgnoredResult>.self, from: data) {
            return .httpStatus(statusCode, envelope.failureMessage)
        }
        let text = String(data: data.prefix(500), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return .httpStatus(statusCode, text.isEmpty ? "Cloudflare returned an unreadable response body." : text)
    }

    private func decode<Value: Decodable>(_ type: Value.Type, from data: Data) throws -> Value {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            // The coding path can contain resource names, so it stays private in the system log.
            Self.logger.error("Could not decode \(String(describing: type), privacy: .public): \(String(describing: error), privacy: .private)")
            throw CloudflareAPIError.decoding
        }
    }

    private static func isLastPage(
        itemCount: Int,
        collectedCount: Int,
        requestedSize: Int,
        info: CloudflareResultInfo?
    ) -> Bool {
        if itemCount == 0 {
            return true
        }
        if let totalCount = info?.totalCount {
            return collectedCount >= totalCount
        }
        // Cloudflare may cap `per_page` below the requested value, so prefer what it reports.
        return itemCount < (info?.perPage ?? requestedSize)
    }

    private static func describe(_ error: any Error) -> String {
        let error = error as NSError
        return "\(error.domain) \(error.code)"
    }
}

extension URLSession {
    /// Keeps nothing on disk: no cache, no cookies, no stored credentials.
    nonisolated static let cloudflare: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        // Waiting rides out a brief loss of signal, but without a limit it would wait for days.
        configuration.waitsForConnectivity = true
        configuration.timeoutIntervalForResource = 120
        return URLSession(configuration: configuration)
    }()
}
