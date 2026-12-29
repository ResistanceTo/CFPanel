import Foundation

/// What CFPanel saves to restore a session on the next launch.
nonisolated struct StoredCredentials: Codable, Equatable, Sendable {
    /// Empty for OAuth, whose tokens are kept by `OAuthTokenStore`.
    let token: String
    let accountID: String
    var method: AuthenticationMethod = .accountToken
    var oauthAccountName: String?

    enum CodingKeys: String, CodingKey {
        case token, accountID, oauthAccountName
        case method = "authenticationMethod"
    }

    init(token: String, accountID: String, method: AuthenticationMethod = .accountToken, oauthAccountName: String? = nil) {
        self.token = token
        self.accountID = accountID
        self.method = method
        self.oauthAccountName = oauthAccountName
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        token = try container.decode(String.self, forKey: .token)
        accountID = try container.decode(String.self, forKey: .accountID)
        // Versions before OAuth support did not write the method.
        method = try container.decodeIfPresent(AuthenticationMethod.self, forKey: .method) ?? .accountToken
        oauthAccountName = try container.decodeIfPresent(String.self, forKey: .oauthAccountName)
    }
}

nonisolated struct CredentialStore: Sendable {
    private let item: any SecureItem
    /// Where the first versions stored the token, as JSON or as the bare token text.
    private let legacyItem: any SecureItem
    /// Those versions kept the account ID in `UserDefaults`.
    private let legacyAccountID: @Sendable () -> String

    init(
        item: any SecureItem = KeychainItem(service: "org.zhaohe.CFPanel.cloudflare-token.local"),
        legacyItem: any SecureItem = KeychainItem(
            service: "org.zhaohe.CFPanel.cloudflare-token",
            includesSyncedItems: true
        ),
        legacyAccountID: @escaping @Sendable () -> String = {
            UserDefaults.standard.string(forKey: "cloudflare_account_id") ?? ""
        }
    ) {
        self.item = item
        self.legacyItem = legacyItem
        self.legacyAccountID = legacyAccountID
    }

    /// Returns the saved credentials, moving ones from an early version to the current location.
    func load() throws -> StoredCredentials? {
        if let data = try item.read() {
            return try JSONDecoder().decode(StoredCredentials.self, from: data)
        }
        guard let data = try legacyItem.read() else { return nil }

        let credentials = try decodeLegacy(data)
        try save(credentials)
        // A leftover does no harm: the new item wins from now on, and signing out deletes both.
        try? legacyItem.delete()
        return credentials
    }

    func save(_ credentials: StoredCredentials) throws {
        try item.write(JSONEncoder().encode(credentials))
    }

    func delete() throws {
        try item.delete()
        try legacyItem.delete()
    }

    private func decodeLegacy(_ data: Data) throws -> StoredCredentials {
        do {
            return try JSONDecoder().decode(StoredCredentials.self, from: data)
        } catch {
            guard let token = String(data: data, encoding: .utf8)?.trimmed.nonEmpty,
                  token.hasPrefix("{") == false, token.hasPrefix("[") == false
            else {
                throw error
            }
            return StoredCredentials(token: token, accountID: legacyAccountID().trimmed)
        }
    }
}
