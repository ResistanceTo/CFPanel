import Foundation
import Testing
@testable import CFPanel

struct EndpointTests {
    private func url(_ endpoint: Endpoint) throws -> String {
        try endpoint.url(relativeTo: CloudflareAPI.baseURL).absoluteString
    }

    @Test func encodesEachSegmentExactlyOnce() throws {
        let endpoint = Endpoint.account("acc", "values", "user:1/näme 50%?")
        #expect(try url(endpoint) == "https://api.cloudflare.com/client/v4/accounts/acc/values/user%3A1%2Fn%C3%A4me%2050%25%3F")
    }

    @Test func encodesPlusInQueryValues() throws {
        let endpoint = Endpoint.zone("z").setting(query: [URLQueryItem(name: "cursor", value: "a+b/c==")])
        #expect(try url(endpoint) == "https://api.cloudflare.com/client/v4/zones/z?cursor=a%2Bb/c%3D%3D")
    }

    @Test func settingReplacesItemsWithTheSameName() throws {
        let endpoint = Endpoint.zone("z")
            .setting(query: [URLQueryItem(name: "page", value: "1"), URLQueryItem(name: "per_page", value: "50")])
            .setting(query: [URLQueryItem(name: "page", value: "2")])
        #expect(try url(endpoint) == "https://api.cloudflare.com/client/v4/zones/z?per_page=50&page=2")
    }

    @Test(arguments: ["", ".", ".."])
    func rejectsSegmentsThatWouldAddressAnotherResource(segment: String) {
        #expect(throws: CloudflareAPIError.invalidRequest) {
            try url(Endpoint.zone("z", "dns_records", segment))
        }
    }
}

struct RetryPolicyTests {
    private let policy = RetryPolicy(baseDelay: .milliseconds(10))

    @Test func retriesOnlyReadOnlyRequests() {
        #expect(policy.delay(afterStatus: 503, retryAfter: nil, attempt: 1, isReadOnly: true) == .milliseconds(10))
        #expect(policy.delay(afterStatus: 503, retryAfter: nil, attempt: 2, isReadOnly: true) == .milliseconds(30))
        #expect(policy.delay(afterStatus: 503, retryAfter: nil, attempt: 3, isReadOnly: true) == nil)
        #expect(policy.delay(afterStatus: 503, retryAfter: nil, attempt: 1, isReadOnly: false) == nil)
        #expect(policy.delay(afterStatus: 404, retryAfter: nil, attempt: 1, isReadOnly: true) == nil)
    }

    @Test func honorsRetryAfterUpToTheLimit() {
        #expect(policy.delay(afterStatus: 429, retryAfter: "2", attempt: 1, isReadOnly: true) == .seconds(2))
        #expect(policy.delay(afterStatus: 429, retryAfter: "3600", attempt: 1, isReadOnly: true) == .seconds(60))
        #expect(policy.delay(afterStatus: 429, retryAfter: "soon", attempt: 1, isReadOnly: true) == .milliseconds(10))
    }

    @Test func parsesHTTPDates() {
        let now = Date(timeIntervalSince1970: 1_445_412_480)
        #expect(RetryPolicy.seconds(fromRetryAfter: "Wed, 21 Oct 2015 07:28:30 GMT", now: now) == 30)
        #expect(RetryPolicy.seconds(fromRetryAfter: "Wed, 21 Oct 2015 07:00:00 GMT", now: now) == 0)
    }

    @Test func retriesOnlyTransientErrors() {
        #expect(policy.delay(after: URLError(.timedOut), attempt: 1, isReadOnly: true) != nil)
        #expect(policy.delay(after: URLError(.cancelled), attempt: 1, isReadOnly: true) == nil)
        #expect(policy.delay(after: CancellationError(), attempt: 1, isReadOnly: true) == nil)
    }
}

struct CloudflareDateTests {
    @Test(arguments: [
        ("2024-01-01T05:20:00Z", 1_704_086_400.0),
        ("2024-01-01T05:20:00.12345Z", 1_704_086_400.12345),
        ("2021-04-20T19:35:29.0749819Z", 1_618_947_329.0749819),
        ("2024-01-01T06:20:00.5+01:00", 1_704_086_400.5),
        ("2024-01-01", 1_704_067_200.0)
    ])
    func parsesEveryFormatCloudflareUses(text: String, expected: Double) throws {
        let date = try #require(CloudflareDate.parse(text))
        #expect(abs(date.timeIntervalSince1970 - expected) < 0.001)
    }

    @Test(arguments: ["", "soon", "2024-13-01T00:00:00Z", "."])
    func rejectsOtherText(text: String) {
        #expect(CloudflareDate.parse(text) == nil)
    }
}

struct RequestRedactorTests {
    private func describe(_ endpoint: Endpoint) throws -> String {
        RequestRedactor.describe(try endpoint.url(relativeTo: CloudflareAPI.baseURL))
    }

    @Test func removesNamesAndValues() throws {
        let endpoint = Endpoint
            .account("acc", "storage", "kv", "namespaces", "ns", "values", "secret/key")
            .setting(query: [URLQueryItem(name: "expiration", value: "123")])
        #expect(try describe(endpoint)
            == "/client/v4/accounts/{account}/storage/kv/namespaces/{namespace}/values/{key}?expiration=<redacted>")
    }

    @Test func keepsWordsThatDescribeTheOperation() throws {
        #expect(try describe(.zone("z", "dns_records", "scan", "review")) == "/client/v4/zones/{zone}/dns_records/scan/review")
        #expect(try describe(.zone("z", "rulesets", "phases", "http_ratelimit", "entrypoint"))
            == "/client/v4/zones/{zone}/rulesets/phases/http_ratelimit/entrypoint")
        #expect(try describe(.account("a", "pages", "projects", "shop", "deployments", "d1", "retry"))
            == "/client/v4/accounts/{account}/pages/projects/{project}/deployments/{deployment}/retry")
    }
}

struct RequestBodyTests {
    @Test func writesMultipartFields() {
        let body = RequestBody.multipart(
            [
                MultipartField(name: "proxied", data: Data("true".utf8)),
                MultipartField(name: "file", data: Data("zone".utf8), fileName: "my \"zone\"\n.txt")
            ],
            boundary: "B"
        )
        #expect(body.contentType == "multipart/form-data; boundary=B")
        #expect(String(data: body.data, encoding: .utf8) == [
            "--B",
            #"Content-Disposition: form-data; name="proxied""#,
            "Content-Type: text/plain",
            "",
            "true",
            "--B",
            #"Content-Disposition: form-data; name="file"; filename="my %22zone%22%0A.txt""#,
            "Content-Type: text/plain",
            "",
            "zone",
            "--B--",
            ""
        ].joined(separator: "\r\n"))
    }
}

struct CloudflareAPITests {
    // MARK: - Envelope

    @Test func reportsFailuresFromTheEnvelope() async throws {
        let server = StubServer { _ in .json(#"{"success":false,"errors":[{"code":81057,"message":"Record exists"}],"messages":["Try again"]}"#) }
        let api = await server.makeAPI()
        await #expect(throws: CloudflareAPIError.api("[81057] Record exists\nTry again")) {
            try await api.fetchZoneDetails(zoneID: "z")
        }
    }

    @Test func reportsStatusAndMessageOfFailedRequests() async throws {
        let server = StubServer { request in
            request.path.hasSuffix("/a") ? .failure(403, message: "Forbidden") : .json("<html>", status: 418)
        }
        let api = await server.makeAPI()
        await #expect(throws: CloudflareAPIError.httpStatus(403, "[1000] Forbidden")) {
            try await api.fetchZoneDetails(zoneID: "a")
        }
        await #expect(throws: CloudflareAPIError.httpStatus(418, "<html>")) {
            try await api.fetchZoneDetails(zoneID: "b")
        }
    }

    @Test func refusesToSendWithoutToken() async {
        let server = StubServer { _ in .zones }
        let api = await server.makeAPI(token: nil)
        await #expect(throws: CloudflareAPIError.missingToken) { try await api.listZones() }
        #expect(server.requests.isEmpty)
    }

    // MARK: - Pagination

    @Test func followsPagesUntilTheTotalIsReached() async throws {
        let server = StubServer { request in
            let page = Int(request.query["page"] ?? "") ?? 0
            let info = #"{"page":\#(page),"per_page":2,"total_count":3}"#
            return page == 1
                ? .result(#"[{"id":"1","name":"a","status":"active"},{"id":"2","name":"b","status":"active"}]"#, info: info)
                : .result(#"[{"id":"3","name":"c","status":"active"}]"#, info: info)
        }
        let zones = try await server.makeAPI().listZones()
        #expect(zones.map(\.id) == ["1", "2", "3"])
        #expect(server.requests.map(\.query) == [["per_page": "50", "page": "1"], ["per_page": "50", "page": "2"]])
    }

    @Test func followsCursors() async throws {
        let server = StubServer { request in
            request.query["cursor"] == nil
                ? .result(#"{"buckets":[{"name":"one"}]}"#, info: #"{"cursor":"next+1","per_page":1000}"#)
                : .result(#"{"buckets":[{"name":"two"}]}"#, info: #"{"per_page":1000}"#)
        }
        let buckets = try await server.makeAPI().listR2Buckets(accountID: "acc")
        #expect(buckets.map(\.name) == ["one", "two"])
        #expect(server.requests.last?.query["cursor"] == "next+1")
        #expect(server.requests.allSatisfy { $0.query["page"] == nil })
    }

    /// The endpoint returns every route and ignores `page`. Paging through it would repeat them.
    @Test func requestsUnpagedListsOnce() async throws {
        let routes = (1 ... 150).map { #"{"id":"\#($0)","pattern":"*","script":"s"}"# }.joined(separator: ",")
        let server = StubServer { _ in .result("[\(routes)]") }
        #expect(try await server.makeAPI().listWorkerRoutes(zoneID: "z").count == 150)
        #expect(server.requests.count == 1)
    }

    // MARK: - Retries

    @Test func retriesReadsAfterServerErrors() async throws {
        let attempts = Counter()
        let server = StubServer { _ in attempts.next() < 3 ? .failure(502) : .zones }
        #expect(try await server.makeAPI().listZones().count == 2)
        #expect(server.requests.count == 3)
    }

    @Test func neverRepeatsWrites() async {
        let server = StubServer { _ in .failure(502) }
        let api = await server.makeAPI()
        await #expect(throws: CloudflareAPIError.self) { try await api.purgeEverything(zoneID: "z") }
        #expect(server.requests.count == 1)
    }

    // MARK: - Session

    @Test func doesNotRefreshAccountTokens() async {
        let server = StubServer { _ in .failure(401) }
        let api = await server.makeAPI(accessTokenProvider: { "someone else's token" })
        await #expect(throws: CloudflareAPIError.unauthorized) { try await api.listZones() }
        #expect(server.requests.map(\.token) == ["token"])
    }

    @Test func retriesOnceWithRefreshedOAuthToken() async throws {
        let server = StubServer { $0.token == "new" ? .zones : .failure(401) }
        let api = await server.makeAPI(token: "old", isRefreshable: true, accessTokenProvider: { "new" })
        #expect(try await api.listZones().count == 2)
        #expect(try await api.listZones().count == 2)
        #expect(server.requests.map(\.token) == ["old", "new", "new"])
    }

    @Test func givesUpWhenRefreshReturnsTheRejectedToken() async {
        let server = StubServer { _ in .failure(401) }
        let api = await server.makeAPI(token: "old", isRefreshable: true, accessTokenProvider: { "old" })
        await #expect(throws: CloudflareAPIError.unauthorized) { try await api.listZones() }
        #expect(server.requests.count == 1)
    }

    @Test func signingOutDuringRefreshDoesNotReviveTheSession() async throws {
        let gate = Gate()
        let server = StubServer { _ in .failure(401) }
        let api = await server.makeAPI(token: nil, accessTokenProvider: {
            await gate.pass()
            return "new"
        })
        let sessionID = await api.startSession(token: "old", isRefreshable: true)

        let zones = Task { try await api.listZones() }
        await gate.waitForArrival()
        await api.endSession(sessionID)
        await gate.open()

        await #expect(throws: CancellationError.self) { try await zones.value }
        await #expect(throws: CloudflareAPIError.missingToken) { try await api.listZones() }
    }

    @Test func endingAnOldSessionKeepsTheCurrentOne() async throws {
        let server = StubServer { _ in .zones }
        let api = await server.makeAPI(token: nil)
        let old = await api.startSession(token: "old", isRefreshable: false)
        _ = await api.startSession(token: "new", isRefreshable: false)
        await api.endSession(old)
        _ = try await api.listZones()
        #expect(server.requests.map(\.token) == ["new"])
    }

    // MARK: - Endpoints

    @Test func writesKVValueToTheExactKey() async throws {
        let server = StubServer { _ in .result("{}") }
        let api = await server.makeAPI()
        try await api.writeKVValue(
            accountID: "acc",
            namespaceID: "ns",
            key: "user/1 a",
            value: "v",
            metadata: nil,
            expiration: .ttl(seconds: 60)
        )
        let request = try #require(server.requests.first)
        #expect(request.method == "PUT")
        #expect(request.path == "/accounts/acc/storage/kv/namespaces/ns/values/user%2F1%20a")
        #expect(request.query == ["expiration_ttl": "60"])
        #expect(request.body == Data("v".utf8))
    }

    /// Saving an edit rewrites the metadata, so opening the editor without it would erase it.
    @Test func failsToLoadKVValueWithoutItsMetadata() async {
        let server = StubServer { $0.path.contains("/metadata/") ? .failure(403) : .json("value") }
        let api = await server.makeAPI()
        await #expect(throws: CloudflareAPIError.self) {
            try await api.fetchKVValue(accountID: "acc", namespaceID: "ns", key: "k")
        }
    }

    @Test func emptyListsMayBeNull() async throws {
        let api = await StubServer { _ in .result("null") }.makeAPI()
        #expect(try await api.listWorkerScripts(accountID: "acc").isEmpty)
        #expect(try await api.listWorkerRoutes(zoneID: "a").isEmpty)
        #expect(try await api.listPagesDomains(accountID: "acc", projectName: "p").isEmpty)
        #expect(try await api.listVectorizeIndexes(accountID: "acc").isEmpty)
    }

    @Test func treatsUnknownKVMetadataAsNone() async throws {
        let server = StubServer { request in
            request.path.contains("/metadata/") ? .failure(404) : .json("text")
        }
        let snapshot = try await server.makeAPI().fetchKVValue(accountID: "acc", namespaceID: "ns", key: "k")
        #expect(snapshot.metadata == nil)
    }

    @Test func loadsKVValueThatHasNoMetadata() async throws {
        let server = StubServer { $0.path.contains("/metadata/") ? .result("null") : .json("value") }
        let snapshot = try await server.makeAPI().fetchKVValue(accountID: "acc", namespaceID: "ns", key: "k")
        #expect(snapshot.value == "value")
        #expect(snapshot.metadata == nil)
        #expect(snapshot.isEditable)
    }

    @Test func enablesEmailRoutingWithPOST() async throws {
        let server = StubServer { _ in .result(#"{"enabled":true,"status":"ready"}"#) }
        #expect(try await server.makeAPI().enableEmailRouting(zoneID: "z").enabled)
        #expect(server.requests.map { "\($0.method) \($0.path)" } == ["POST /zones/z/email/routing/dns"])
    }

    @Test func sendsRejectedDNSRecordsAsObjects() async throws {
        let server = StubServer { _ in .result("{}") }
        try await server.makeAPI().reviewScannedDNSRecords(zoneID: "z", accepts: [], rejects: ["r1"])
        #expect(server.requests.first?.json == .object([
            "accepts": .array([]),
            "rejects": .array([.object(["id": .string("r1")])])
        ]))
    }

    @Test func loadsTraffic() async throws {
        let server = StubServer { _ in
            .json("""
            {"data":{"viewer":{"zones":[{
              "totals":[{"uniq":{"uniques":7},"sum":{"requests":100,"bytes":5000000000,"cachedRequests":40,
                "cachedBytes":100,"threats":1,"pageViews":2,
                "responseStatusMap":[{"edgeResponseStatus":200,"requests":90},{"edgeResponseStatus":503,"requests":10}],
                "countryMap":[{"clientCountryName":"DE","requests":3},{"clientCountryName":"US","requests":97}],
                "contentTypeMap":[{"edgeResponseContentTypeName":"","requests":1}]}}],
              "series":[{"sum":{"requests":60,"bytes":1},"dimensions":{"timeslot":"2026-01-02"}},
                        {"sum":{"requests":40,"bytes":2},"dimensions":{"timeslot":"2026-01-01"}}]
            }]}},"errors":null}
            """)
        }
        let snapshot = try #require(try await server.makeAPI().fetchTraffic(zoneID: "z", range: .last7Days))
        #expect(snapshot.totalRequests == 100)
        #expect(snapshot.totalBandwidth == 5_000_000_000)
        #expect(snapshot.timeseries.map(\.requests) == [40, 60])
        #expect(snapshot.health?.errorRate == 0.1)
        #expect(snapshot.insights?.topCountries.map(\.id) == ["US", "DE"])
        #expect(snapshot.insights?.topContentTypes.map(\.title) == ["Unknown"])
    }

    @Test func reportsGraphQLErrors() async {
        let server = StubServer { _ in .json(#"{"data":null,"errors":[{"message":"not authorized"}]}"#) }
        let api = await server.makeAPI()
        await #expect(throws: CloudflareAPIError.graphQL("not authorized")) {
            try await api.fetchTraffic(zoneID: "z", range: .last24Hours)
        }
    }
}
