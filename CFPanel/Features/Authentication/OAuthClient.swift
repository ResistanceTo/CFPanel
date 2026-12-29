import CryptoKit
import Foundation
import OSLog

nonisolated enum OAuthConfig {
    static let callbackScheme = "cfpanel"
    static let authorizationURL = URL(string: "https://dash.cloudflare.com/oauth2/auth")!
    static let tokenURL = URL(string: "https://dash.cloudflare.com/oauth2/token")!
    static let revokeURL = URL(string: "https://dash.cloudflare.com/oauth2/revoke")!
    static let userInfoURL = URL(string: "https://dash.cloudflare.com/oauth2/userinfo")!

    static var clientID: String? { infoValue("CFPANEL_CLOUDFLARE_OAUTH_CLIENT_ID") }
    static var redirectURI: String? { infoValue("CFPANEL_CLOUDFLARE_OAUTH_REDIRECT_URI") }

    static var isConfigured: Bool {
        clientID != nil && redirectURI != nil
    }

    private static func infoValue(_ key: String) -> String? {
        (Bundle.main.object(forInfoDictionaryKey: key) as? String)?.trimmed.nonEmpty
    }
}

/// The access and refresh tokens as saved in the Keychain.
nonisolated struct OAuthTokenPayload: Codable, Equatable, Sendable {
    let accessToken: String
    let refreshToken: String?
    let expiresAt: Date
    let scope: String

    var grantedScopes: [String] {
        scope.split(separator: " ").map(String.init).sorted()
    }

    func isExpiring(at date: Date = Date()) -> Bool {
        expiresAt <= date.addingTimeInterval(120)
    }
}

/// One authorization attempt. The verifier proves to Cloudflare that the code is redeemed by the app
/// that asked for it, and the state proves that the callback answers this attempt.
nonisolated struct OAuthAuthorizationRequest: Sendable {
    let url: URL
    let state: String
    let codeVerifier: String

    init(scopes: [String]) throws {
        guard let clientID = OAuthConfig.clientID, let redirectURI = OAuthConfig.redirectURI else {
            throw CloudflareAPIError.api("Cloudflare OAuth is not configured in this build.")
        }
        try self.init(clientID: clientID, redirectURI: redirectURI, scopes: scopes)
    }

    init(clientID: String, redirectURI: String, scopes: [String]) throws {
        state = Self.randomToken()
        codeVerifier = Self.randomToken()

        var components = URLComponents(url: OAuthConfig.authorizationURL, resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: scopes.sorted().joined(separator: " ")),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: Self.codeChallenge(for: codeVerifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        guard let url = components?.url else {
            throw CloudflareAPIError.invalidRequest
        }
        self.url = url
    }

    /// Returns the authorization code from Cloudflare's callback. The state is checked before anything
    /// else in the URL is trusted.
    func authorizationCode(from callbackURL: URL) throws -> String {
        let items = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value?.nonEmpty
        }

        guard value("state") == state else {
            throw CloudflareAPIError.api("Cloudflare OAuth state validation failed. Please try again.")
        }

        if let error = value("error") {
            let description = value("error_description")
            if error == "invalid_scope", let description {
                throw CloudflareAPIError.api("""
                Cloudflare OAuth client scope configuration is incomplete.

                \(description)

                Open your Cloudflare OAuth client settings and add the missing scope to the client before signing in again.
                """)
            }
            throw CloudflareAPIError.api(description.map { "\(error): \($0)" } ?? error)
        }

        guard let code = value("code") else {
            throw CloudflareAPIError.api("Cloudflare OAuth callback is missing the authorization code.")
        }
        return code
    }

    static func codeChallenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    /// 256 random bits. `SymmetricKey` traps instead of returning predictable bytes when the system
    /// random generator fails.
    private static func randomToken() -> String {
        base64URL(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Talks to Cloudflare's OAuth endpoints. Tokens, codes, and identities are never logged.
nonisolated struct OAuthClient: Sendable {
    private static let logger = Logger(subsystem: "org.zhaohe.CFPanel", category: "OAuth")

    var urlSession: URLSession = .cloudflare
    var clientID: String? = OAuthConfig.clientID
    var redirectURI: String? = OAuthConfig.redirectURI

    func exchange(code: String, codeVerifier: String) async throws -> OAuthTokenPayload {
        guard let clientID, let redirectURI else {
            throw CloudflareAPIError.api("Cloudflare OAuth is not configured in this build.")
        }

        let (data, statusCode) = try await post(OAuthConfig.tokenURL, form: [
            "grant_type": "authorization_code",
            "client_id": clientID,
            "code": code,
            "redirect_uri": redirectURI,
            "code_verifier": codeVerifier
        ])
        guard (200 ... 299).contains(statusCode) else {
            throw CloudflareAPIError.api(Self.failureMessage(from: data) ?? "Cloudflare OAuth token exchange failed.")
        }
        return try decodeTokens(data, replacing: nil)
    }

    /// Exchanges the refresh token for new tokens. Throws `unauthorized` only when Cloudflare rejects
    /// the refresh token, so an outage does not sign the user out.
    func refresh(_ payload: OAuthTokenPayload) async throws -> OAuthTokenPayload {
        guard let clientID, let refreshToken = payload.refreshToken?.nonEmpty else {
            throw CloudflareAPIError.unauthorized
        }

        let (data, statusCode) = try await post(OAuthConfig.tokenURL, form: [
            "grant_type": "refresh_token",
            "client_id": clientID,
            "refresh_token": refreshToken
        ])
        switch statusCode {
        case 200 ... 299:
            return try decodeTokens(data, replacing: payload)
        case 400, 401, 403:
            throw CloudflareAPIError.unauthorized
        case 429:
            throw CloudflareAPIError.rateLimited
        default:
            throw CloudflareAPIError.httpStatus(statusCode, "Cloudflare could not refresh the OAuth session.")
        }
    }

    /// Best effort: the local copy is already gone, and the token expires on its own.
    func revoke(_ payload: OAuthTokenPayload) async {
        guard let clientID else { return }
        _ = try? await post(OAuthConfig.revokeURL, form: [
            "client_id": clientID,
            "token": payload.refreshToken ?? payload.accessToken
        ])
    }

    /// The email or name to show for the signed-in user, when Cloudflare shares it.
    func fetchDisplayName(accessToken: String) async -> String? {
        struct UserInfo: Decodable {
            let email: String?
            let name: String?
        }

        var request = URLRequest(url: OAuthConfig.userInfoURL)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await urlSession.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let info = try? JSONDecoder().decode(UserInfo.self, from: data)
        else {
            return nil
        }
        return info.email?.nonEmpty ?? info.name?.nonEmpty
    }

    private func post(_ url: URL, form: [String: String]) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formBody(form)

        let (data, response) = try await urlSession.data(for: request)
        guard let statusCode = (response as? HTTPURLResponse)?.statusCode else {
            throw CloudflareAPIError.invalidResponse
        }
        Self.logger.debug("\(url.path(), privacy: .public) \(form["grant_type"] ?? "", privacy: .public) -> \(statusCode)")
        return (data, statusCode)
    }

    private func decodeTokens(_ data: Data, replacing previous: OAuthTokenPayload?) throws -> OAuthTokenPayload {
        struct TokenResponse: Decodable {
            let accessToken: String
            let refreshToken: String?
            let expiresIn: Int
            let scope: String?

            enum CodingKeys: String, CodingKey {
                case scope
                case accessToken = "access_token"
                case refreshToken = "refresh_token"
                case expiresIn = "expires_in"
            }
        }

        guard let response = try? JSONDecoder().decode(TokenResponse.self, from: data) else {
            throw CloudflareAPIError.decoding
        }
        return OAuthTokenPayload(
            accessToken: response.accessToken,
            refreshToken: response.refreshToken ?? previous?.refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(response.expiresIn)),
            scope: response.scope ?? previous?.scope ?? ""
        )
    }

    private static func failureMessage(from data: Data) -> String? {
        struct Failure: Decodable {
            let error: String?
            let errorDescription: String?

            enum CodingKeys: String, CodingKey {
                case error
                case errorDescription = "error_description"
            }
        }

        let failure = try? JSONDecoder().decode(Failure.self, from: data)
        return failure?.errorDescription?.nonEmpty ?? failure?.error?.nonEmpty
    }

    private static func formBody(_ parameters: [String: String]) -> Data {
        let allowed = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
        )
        let pairs = parameters.sorted { $0.key < $1.key }.map { key, value in
            "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }
        return Data(pairs.joined(separator: "&").utf8)
    }
}
