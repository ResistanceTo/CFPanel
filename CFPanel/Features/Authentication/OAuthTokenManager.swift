import Foundation

/// Owns the saved OAuth tokens and refreshes them, one refresh at a time.
///
/// Cloudflare replaces the refresh token on every use. Two refreshes with the same one would invalidate
/// the session, so reading the saved tokens and starting a refresh happen without suspending in between.
actor OAuthTokenManager {
    private let item: any SecureItem
    private let client: OAuthClient
    private var refreshTask: Task<OAuthTokenPayload, any Error>?

    init(
        item: any SecureItem = KeychainItem(service: "org.zhaohe.CFPanel.cloudflare-oauth"),
        client: OAuthClient = OAuthClient()
    ) {
        self.item = item
        self.client = client
    }

    /// Returns tokens that stay valid for the next minutes, refreshing them when needed.
    func validTokens() async throws -> OAuthTokenPayload? {
        if let refreshTask {
            return try await refreshTask.value
        }
        guard let data = try item.read() else { return nil }
        let payload = try JSONDecoder().decode(OAuthTokenPayload.self, from: data)
        guard payload.isExpiring() else { return payload }

        let task = Task { [client] in
            let refreshed = try await client.refresh(payload)
            // Signing out cancels the task. Tokens that arrive afterwards must not be saved again.
            try Task.checkCancellation()
            try save(refreshed)
            return refreshed
        }
        refreshTask = task
        defer {
            if refreshTask == task {
                refreshTask = nil
            }
        }
        return try await task.value
    }

    func save(_ payload: OAuthTokenPayload) throws {
        try item.write(JSONEncoder().encode(payload))
    }

    /// Forgets the tokens and returns them, so the caller can revoke them.
    @discardableResult
    func removeTokens() throws -> OAuthTokenPayload? {
        refreshTask?.cancel()
        refreshTask = nil

        let payload = try? item.read().map { try JSONDecoder().decode(OAuthTokenPayload.self, from: $0) }
        try item.delete()
        return payload
    }
}
