import Foundation
import Testing
@testable import CFPanel

struct OAuthAuthorizationTests {
    private func request() throws -> OAuthAuthorizationRequest {
        try OAuthAuthorizationRequest(clientID: "client", redirectURI: "https://example.com/callback", scopes: ["zone.read", "dns.read"])
    }

    private func callback(_ query: String) throws -> URL {
        try #require(URL(string: "cfpanel://oauth/callback?\(query)"))
    }

    /// The example from RFC 7636, appendix B.
    @Test func derivesCodeChallenge() {
        #expect(OAuthAuthorizationRequest.codeChallenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
            == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    @Test func buildsAuthorizationURL() throws {
        let request = try request()
        let items = try #require(URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems)
        let query = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value) })
        #expect(request.url.host() == "dash.cloudflare.com")
        #expect(query["scope"] == "dns.read zone.read")
        #expect(query["state"] == request.state)
        #expect(query["code_challenge_method"] == "S256")
        #expect(query["code_challenge"] == OAuthAuthorizationRequest.codeChallenge(for: request.codeVerifier))
        #expect(request.url.absoluteString.contains(request.codeVerifier) == false)
    }

    @Test func usesFreshSecretsForEveryAttempt() throws {
        let (first, second) = (try request(), try request())
        #expect(first.state != second.state)
        #expect(first.codeVerifier != second.codeVerifier)
        #expect(first.codeVerifier.count == 43)
    }

    @Test func returnsCodeOnlyForMatchingState() throws {
        let request = try request()
        #expect(try request.authorizationCode(from: callback("code=abc&state=\(request.state)")) == "abc")
        #expect(throws: CloudflareAPIError.self) { try request.authorizationCode(from: callback("code=abc&state=other")) }
        #expect(throws: CloudflareAPIError.self) { try request.authorizationCode(from: callback("code=abc")) }
        #expect(throws: CloudflareAPIError.self) { try request.authorizationCode(from: callback("state=\(request.state)")) }
    }

    @Test func reportsErrorsOnlyForMatchingState() throws {
        let request = try request()
        #expect(throws: CloudflareAPIError.api("access_denied: No")) {
            try request.authorizationCode(from: callback("error=access_denied&error_description=No&state=\(request.state)"))
        }
        #expect(throws: CloudflareAPIError.api("Cloudflare OAuth state validation failed. Please try again.")) {
            try request.authorizationCode(from: callback("error=Call%20555&state=forged"))
        }
    }
}

struct OAuthPermissionTests {
    /// Cloudflare rejects a sign-in that asks for a scope the client does not have. Changing this list
    /// means changing the OAuth client as well.
    private static let readScopes: Set<String> = [
        "account-settings.read", "zone.read", "dns.read", "analytics.read", "account-analytics.read",
        "zone-settings.read", "zone-waf.read", "config-settings.read", "origin.read", "dynamic-redirect.read",
        "transform-rules.read", "page.read", "workers-scripts.read", "workers-routes.read", "workers-r2.read",
        "d1.read", "workers-kv-storage.read", "queues.read", "vectorize.read", "email-routing-rule.read",
        "email-routing-address.read", "email-sending.read", "account-logs.read", "access-audit-log.read"
    ]

    @Test func startsReadOnly() {
        let selection = OAuthPermissionSelection()
        #expect(selection.preset == .readOnly)
        #expect(selection.scopes == Self.readScopes)
    }

    @Test func readWriteAddsWriteScopes() {
        var selection = OAuthPermissionSelection()
        selection.apply(.readWrite)
        #expect(selection.preset == .readWrite)
        #expect(selection.scopes.isSuperset(of: Self.readScopes))
        #expect(selection.scopes.contains("cache.purge"))
        #expect(selection.scopes.count == 43)
    }

    @Test func turningReadOffAlsoTurnsWriteOff() {
        var selection = OAuthPermissionSelection()
        selection.toggleEdit("dns")
        #expect(selection.preset == nil)
        #expect(selection.scopes.contains("dns.write"))
        selection.toggleRead("dns")
        #expect(selection.scopes.isDisjoint(with: ["dns.read", "dns.write"]))
        selection.toggleEdit("dns")
        #expect(selection.scopes.contains("dns.write") == false)
    }

    @Test func requiredPermissionStaysOn() {
        var selection = OAuthPermissionSelection()
        selection.toggleRead("zones")
        #expect(selection.scopes.contains("zone.read"))
    }
}

struct OAuthTokenManagerTests {
    private static func tokenItem(expiresIn seconds: TimeInterval) throws -> InMemorySecureItem {
        let payload = OAuthTokenPayload(
            accessToken: "old", refreshToken: "refresh-1", expiresAt: Date().addingTimeInterval(seconds), scope: "zone.read"
        )
        return InMemorySecureItem(String(data: try JSONEncoder().encode(payload), encoding: .utf8))
    }

    private static func manager(_ item: InMemorySecureItem, _ server: StubServer) -> OAuthTokenManager {
        OAuthTokenManager(item: item, client: OAuthClient(urlSession: server.session, clientID: "client", redirectURI: "r"))
    }

    nonisolated private static let refreshed = StubResponse.json(#"{"access_token":"new","refresh_token":"refresh-2","expires_in":3600}"#)

    @Test func returnsValidTokensWithoutRequest() async throws {
        let server = StubServer { _ in Self.refreshed }
        let manager = Self.manager(try Self.tokenItem(expiresIn: 600), server)
        #expect(try await manager.validTokens()?.accessToken == "old")
        #expect(server.requests.isEmpty)
    }

    @Test func refreshesOnceForConcurrentCallers() async throws {
        let server = StubServer { _ in
            try await Task.sleep(for: .milliseconds(20))
            return Self.refreshed
        }
        let item = try Self.tokenItem(expiresIn: 10)
        let manager = Self.manager(item, server)

        let tokens = try await withThrowingTaskGroup(of: String?.self) { group in
            for _ in 0 ..< 10 {
                group.addTask { try await manager.validTokens()?.accessToken }
            }
            var tokens: [String?] = []
            for try await token in group {
                tokens.append(token)
            }
            return tokens
        }
        #expect(tokens == Array(repeating: "new", count: 10))
        #expect(server.requests.map { $0.form["refresh_token"] } == ["refresh-1"])
        // The new refresh token replaces the used one, and the scope is kept.
        #expect(item.text?.contains("refresh-2") == true)
        #expect(try await manager.validTokens()?.grantedScopes == ["zone.read"])
        #expect(server.requests.count == 1)
    }

    @Test(arguments: [(400, CloudflareAPIError.unauthorized), (429, .rateLimited)])
    func distinguishesRejectionFromOtherFailures(status: Int, expected: CloudflareAPIError) async throws {
        let server = StubServer { _ in .json("{}", status: status) }
        let item = try Self.tokenItem(expiresIn: -10)
        let manager = Self.manager(item, server)
        await #expect(throws: expected) { try await manager.validTokens() }
        #expect(item.text != nil)
    }

    @Test func outageDoesNotLookLikeARejection() async throws {
        let server = StubServer { _ in .json("{}", status: 503) }
        let manager = Self.manager(try Self.tokenItem(expiresIn: -10), server)
        let error = await #expect(throws: CloudflareAPIError.self) { try await manager.validTokens() }
        #expect(error != .unauthorized)
    }

    @Test func signingOutDuringRefreshDoesNotSaveNewTokens() async throws {
        let gate = Gate()
        let server = StubServer { _ in
            await gate.pass()
            return Self.refreshed
        }
        let item = try Self.tokenItem(expiresIn: -10)
        let manager = Self.manager(item, server)

        let tokens = Task { try await manager.validTokens() }
        await gate.waitForArrival()
        #expect(try await manager.removeTokens()?.refreshToken == "refresh-1")
        await gate.open()

        await #expect(throws: (any Error).self) { try await tokens.value }
        #expect(item.text == nil)
    }
}

struct CredentialStoreTests {
    private func store(_ item: InMemorySecureItem, legacy: InMemorySecureItem = InMemorySecureItem()) -> CredentialStore {
        CredentialStore(item: item, legacyItem: legacy, legacyAccountID: { " legacy-account " })
    }

    @Test func roundTrips() throws {
        let item = InMemorySecureItem()
        let credentials = StoredCredentials(token: "t", accountID: "a", method: .oauth, oauthAccountName: "me")
        try store(item).save(credentials)
        #expect(try store(item).load() == credentials)
        try store(item).delete()
        #expect(try store(item).load() == nil)
    }

    /// What version 1.1.0 wrote.
    @Test func readsCredentialsOfThePreviousVersion() throws {
        let item = InMemorySecureItem("""
        {"token":"t","tokenMode":"account","accountID":"a","authenticationMethod":"accountToken","oauthGrantedScopes":[]}
        """)
        #expect(try store(item).load() == StoredCredentials(token: "t", accountID: "a"))
    }

    @Test(arguments: [
        ("  plain-token\n", "plain-token", "legacy-account"),
        (#"{"token":"json-token","tokenMode":"account","accountID":"a"}"#, "json-token", "a")
    ])
    func migratesCredentialsOfEarlyVersions(saved: String, token: String, accountID: String) throws {
        let (item, legacy) = (InMemorySecureItem(), InMemorySecureItem(saved))
        #expect(try store(item, legacy: legacy).load() == StoredCredentials(token: token, accountID: accountID))
        #expect(item.text?.contains(token) == true)
        #expect(legacy.text == nil)
    }

    @Test func rejectsDamagedCredentials() {
        #expect(throws: DecodingError.self) { try store(InMemorySecureItem(), legacy: InMemorySecureItem(#"{"tok"#)).load() }
    }
}

struct AuthenticationFlowTests {
    private struct Fixture {
        let container: AppContainer
        let credentials: InMemorySecureItem
        let tokens: InMemorySecureItem
    }

    private static func fixture(
        _ server: StubServer,
        credentials: String? = nil,
        tokens: String? = nil
    ) -> Fixture {
        let (credentialItem, tokenItem) = (InMemorySecureItem(credentials), InMemorySecureItem(tokens))
        let container = AppContainer(
            urlSession: server.session,
            credentialStore: CredentialStore(item: credentialItem, legacyItem: InMemorySecureItem(), legacyAccountID: { "" }),
            oauthTokenItem: tokenItem
        )
        return Fixture(container: container, credentials: credentialItem, tokens: tokenItem)
    }

    nonisolated private static let cloudflare: StubServer.Handler = { request in
        if request.path.hasSuffix("/tokens/verify") {
            return .result(#"{"id":"token-id","status":"active"}"#)
        }
        return .zones
    }

    private static let savedToken = #"{"token":"saved","accountID":"\#(testAccountID)"}"#

    @Test func signsInAndOutWithToken() async throws {
        let server = StubServer(Self.cloudflare)
        let fixture = Self.fixture(server, tokens: "leftover")
        let authentication = fixture.container.authentication
        await authentication.restoreSession(preferredZoneID: "")
        #expect(authentication.isRestoring == false)
        #expect(authentication.isSignedIn == false)

        authentication.accountIDInput = " \(testAccountID) "
        authentication.tokenInput = " secret\n"
        await authentication.signInWithToken(preferredZoneID: "b")
        #expect(authentication.isSignedIn)
        #expect(authentication.tokenInput.isEmpty)
        #expect(fixture.container.workspace.selectedZoneID == "b")
        #expect(fixture.credentials.text?.contains("secret") == true)
        #expect(server.requests.allSatisfy { $0.token == "secret" })

        await authentication.signOut()
        #expect(authentication.isSignedIn == false)
        #expect(fixture.container.workspace.zones.isEmpty)
        #expect(fixture.credentials.text == nil)
        #expect(fixture.tokens.text == nil)
        await #expect(throws: CloudflareAPIError.missingToken) {
            try await fixture.container.workspace.api.listZones()
        }
    }

    @Test func checksInputBeforeSendingTheToken() async {
        let server = StubServer(Self.cloudflare)
        let fixture = Self.fixture(server)
        fixture.container.authentication.tokenInput = "secret"
        fixture.container.authentication.accountIDInput = "not-an-id"
        await fixture.container.authentication.signInWithToken(preferredZoneID: "")
        #expect(fixture.container.appModel.alert != nil)
        #expect(server.requests.isEmpty)
    }

    @Test func rejectedTokenIsNotSaved() async {
        let fixture = Self.fixture(StubServer { _ in .failure(401) })
        fixture.container.authentication.tokenInput = "secret"
        fixture.container.authentication.accountIDInput = testAccountID
        await fixture.container.authentication.signInWithToken(preferredZoneID: "")
        #expect(fixture.container.authentication.isSignedIn == false)
        #expect(fixture.credentials.text == nil)
        #expect(fixture.container.appModel.alert != nil)
    }

    @Test func restoresSavedToken() async {
        let fixture = Self.fixture(StubServer(Self.cloudflare), credentials: Self.savedToken)
        await fixture.container.authentication.restoreSession(preferredZoneID: "b")
        #expect(fixture.container.authentication.isSignedIn)
        #expect(fixture.container.workspace.selectedZoneID == "b")
    }

    @Test func keepsSavedCredentialsWhenCloudflareIsDown() async {
        let fixture = Self.fixture(StubServer { _ in throw URLError(.badServerResponse) }, credentials: Self.savedToken)
        await fixture.container.authentication.restoreSession(preferredZoneID: "")
        #expect(fixture.container.authentication.isSignedIn == false)
        #expect(fixture.container.appModel.alert != nil)
        #expect(fixture.credentials.text == Self.savedToken)
    }

    @Test func endsSessionWhenCloudflareRejectsTheToken() async {
        let isRevoked = Counter()
        let server = StubServer { request in
            isRevoked.count > 0 ? .failure(401) : try await Self.cloudflare(request)
        }
        let fixture = Self.fixture(server, credentials: Self.savedToken)
        await fixture.container.authentication.restoreSession(preferredZoneID: "")
        isRevoked.next()

        await fixture.container.dns.loadRecords()
        #expect(fixture.container.authentication.isSignedIn == false)
        #expect(fixture.container.authentication.accountIDInput == testAccountID)
        #expect(fixture.container.appModel.alert?.message.contains("no longer valid") == true)
    }

    /// Some products answer 401 to a valid token that lacks their permission.
    @Test func keepsSessionWhenOnlyOneProductRejectsTheToken() async {
        let server = StubServer { request in
            request.path.hasSuffix("/dns_records") || request.path.contains("/settings/")
                ? .failure(401)
                : try await Self.cloudflare(request)
        }
        let fixture = Self.fixture(server, credentials: Self.savedToken)
        await fixture.container.authentication.restoreSession(preferredZoneID: "")
        await fixture.container.dns.loadRecords()
        await fixture.container.zoneSettings.loadToggles(ZoneToggle.edge)

        #expect(fixture.container.authentication.isSignedIn)
        #expect(fixture.container.appModel.alert == nil)
        #expect(fixture.container.dns.loadFailure != nil)

        // A change the user asked for still reports the failure.
        await fixture.container.zoneSettings.setToggle(.http3, enabled: true)
        #expect(fixture.container.authentication.isSignedIn)
        #expect(fixture.container.appModel.alert?.message == CloudflareAPIError.unauthorized.localizedDescription)
    }

    @Test func restoresOnceForSeveralWindows() async {
        let server = StubServer(Self.cloudflare)
        let fixture = Self.fixture(server, credentials: Self.savedToken)
        let authentication = fixture.container.authentication
        async let first: Void = authentication.restoreSession(preferredZoneID: "")
        async let second: Void = authentication.restoreSession(preferredZoneID: "")
        _ = await (first, second)
        #expect(authentication.isSignedIn)
        #expect(authentication.isRestoring == false)
        #expect(server.requests(to: "/accounts/\(testAccountID)/tokens/verify").count == 1)
    }

    @Test func restoresOAuthSessionAndRevokesItOnSignOut() async throws {
        let server = StubServer { request in
            request.path.hasPrefix("/oauth2/") ? .json("{}") : .zones
        }
        let tokens = OAuthTokenPayload(
            accessToken: "access", refreshToken: "refresh", expiresAt: Date().addingTimeInterval(3600), scope: "zone.read dns.read"
        )
        let fixture = Self.fixture(
            server,
            credentials: #"{"token":"","accountID":"\#(testAccountID)","authenticationMethod":"oauth","oauthAccountName":"me"}"#,
            tokens: String(data: try JSONEncoder().encode(tokens), encoding: .utf8)
        )
        await fixture.container.authentication.restoreSession(preferredZoneID: "")
        let session = try #require(fixture.container.authentication.session)
        #expect(session.oauthGrantedScopes == ["dns.read", "zone.read"])
        #expect(server.requests.map(\.path) == ["/zones"])

        await fixture.container.authentication.signOut()
        #expect(server.requests(to: "/oauth2/revoke").map { $0.form["token"] } == ["refresh"])
        #expect(fixture.tokens.text == nil)
        #expect(fixture.credentials.text == nil)
    }
}
