import Foundation
import Synchronization
@testable import CFPanel

/// A request as Cloudflare would receive it.
nonisolated struct StubRequest: Sendable {
    let method: String
    /// The path below `/client/v4`, still percent-encoded.
    let path: String
    let query: [String: String]
    let headers: [String: String]
    let body: Data

    var token: String? {
        headers["Authorization"]?.replacingOccurrences(of: "Bearer ", with: "")
    }

    var json: JSONValue? {
        try? JSONDecoder().decode(JSONValue.self, from: body)
    }

    var form: [String: String] {
        let items = URLComponents(string: "?" + (String(data: body, encoding: .utf8) ?? ""))?.queryItems ?? []
        return Dictionary(items.map { ($0.name, $0.value ?? "") }) { $1 }
    }
}

nonisolated struct StubResponse: Sendable {
    var status = 200
    var headers: [String: String] = [:]
    var body = Data()

    /// A successful Cloudflare envelope. `result` is JSON.
    static func result(_ result: String, info: String = "null") -> StubResponse {
        StubResponse(body: Data(#"{"success":true,"errors":[],"messages":[],"result":\#(result),"result_info":\#(info)}"#.utf8))
    }

    static func failure(_ status: Int, message: String = "failed", headers: [String: String] = [:]) -> StubResponse {
        StubResponse(
            status: status,
            headers: headers,
            body: Data(#"{"success":false,"errors":[{"code":1000,"message":"\#(message)"}],"messages":[],"result":null}"#.utf8)
        )
    }

    static func json(_ json: String, status: Int = 200) -> StubResponse {
        StubResponse(status: status, body: Data(json.utf8))
    }
}

/// Answers requests of its own `URLSession` in place of Cloudflare, and records them.
nonisolated final class StubServer: Sendable {
    typealias Handler = @Sendable (StubRequest) async throws -> StubResponse

    private static let servers = Mutex<[String: StubServer]>([:])
    fileprivate static let idHeader = "X-Stub-Server"

    let session: URLSession
    private let id = UUID().uuidString
    private let handler: Handler
    private let received = Mutex<[StubRequest]>([])

    init(_ handler: @escaping Handler) {
        self.handler = handler
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        configuration.httpAdditionalHeaders = [Self.idHeader: id]
        session = URLSession(configuration: configuration)
        Self.servers.withLock { $0[id] = self }
    }

    var requests: [StubRequest] {
        received.withLock { $0 }
    }

    func requests(to path: String) -> [StubRequest] {
        requests.filter { $0.path == path }
    }

    fileprivate static func server(for request: URLRequest) -> StubServer? {
        guard let id = request.value(forHTTPHeaderField: idHeader) else { return nil }
        return servers.withLock { $0[id] }
    }

    fileprivate func respond(to request: StubRequest) async throws -> StubResponse {
        received.withLock { $0.append(request) }
        return try await handler(request)
    }

    func makeAPI(
        token: String? = "token",
        isRefreshable: Bool = false,
        accessTokenProvider: CloudflareAPI.AccessTokenProvider? = nil
    ) async -> CloudflareAPI {
        let api = CloudflareAPI(
            urlSession: session,
            retryPolicy: RetryPolicy(baseDelay: .milliseconds(1)),
            accessTokenProvider: accessTokenProvider
        )
        if let token {
            _ = await api.startSession(token: token, isRefreshable: isRefreshable)
        }
        return api
    }
}

nonisolated private final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    private let response = Mutex<Task<Void, Never>?>(nil)

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let server = StubServer.server(for: request), let url = request.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: true)
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }

        let stubRequest = StubRequest(
            method: request.httpMethod ?? "",
            path: components.percentEncodedPath.replacingOccurrences(of: "/client/v4", with: ""),
            query: Dictionary((components.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { $1 },
            headers: request.allHTTPHeaderFields ?? [:],
            body: request.httpBodyStream.map(Self.read) ?? request.httpBody ?? Data()
        )

        let work = Task {
            do {
                let stub = try await server.respond(to: stubRequest)
                try Task.checkCancellation()
                let head = HTTPURLResponse(
                    url: url,
                    statusCode: stub.status,
                    httpVersion: nil,
                    headerFields: stub.headers
                )!
                client?.urlProtocol(self, didReceive: head, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: stub.body)
                client?.urlProtocolDidFinishLoading(self)
            } catch {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }
        response.withLock { $0 = work }
    }

    override func stopLoading() {
        response.withLock { $0?.cancel() }
    }

    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(contentsOf: buffer[..<count])
        }
        return data
    }
}
