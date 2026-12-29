import Foundation
import Observation

/// Signs in and out, and restores the saved session at launch.
@Observable
final class AuthenticationViewModel {
    var accountIDInput = ""
    var tokenInput = ""
    var oauthPermissions = OAuthPermissionSelection()

    /// True from launch until the saved session is restored or found to be missing.
    private(set) var isRestoring = true
    private(set) var isAuthenticating = false
    private(set) var isAuthorizingWithOAuth = false

    @ObservationIgnored private let workspace: Workspace
    @ObservationIgnored private let shell: AppShellActions
    @ObservationIgnored private let credentialStore: CredentialStore
    @ObservationIgnored private let tokenManager: OAuthTokenManager
    @ObservationIgnored private let oauthClient: OAuthClient
    @ObservationIgnored private let authorizer = OAuthAuthorizer()
    @ObservationIgnored private var hasStartedRestoring = false
    @ObservationIgnored private var sessionCheck: Task<Bool, Never>?

    init(
        workspace: Workspace,
        shell: AppShellActions,
        credentialStore: CredentialStore,
        tokenManager: OAuthTokenManager,
        oauthClient: OAuthClient
    ) {
        self.workspace = workspace
        self.shell = shell
        self.credentialStore = credentialStore
        self.tokenManager = tokenManager
        self.oauthClient = oauthClient

        workspace.onUnauthorized = { [weak self] in
            await self?.endSessionIfRejected() ?? false
        }
    }

    var session: AccountSession? {
        workspace.session
    }

    var isSignedIn: Bool {
        session != nil
    }

    // MARK: - Restore

    func restoreSession(preferredZoneID: String) async {
        // Every window asks for this at launch.
        guard hasStartedRestoring == false else { return }
        hasStartedRestoring = true
        defer { isRestoring = false }

        do {
            guard let credentials = try credentialStore.load() else { return }
            accountIDInput = credentials.method == .accountToken ? credentials.accountID : ""

            switch credentials.method {
            case .accountToken:
                try await startSession(credentials, token: credentials.token, preferredZoneID: preferredZoneID)
            case .oauth:
                guard let tokens = try await tokenManager.validTokens() else {
                    try credentialStore.delete()
                    return
                }
                try await startSession(
                    credentials,
                    token: tokens.accessToken,
                    grantedScopes: tokens.grantedScopes,
                    preferredZoneID: preferredZoneID
                )
            }
        } catch {
            // The saved credentials stay, so the next launch can try again after an outage.
            shell.presentError(error)
        }
    }

    // MARK: - Sign in

    func signInWithToken(preferredZoneID: String) async {
        let token = tokenInput.trimmed
        let accountID = accountIDInput.trimmed

        guard token.isEmpty == false else {
            shell.presentError(CloudflareAPIError.api("Paste a Cloudflare API token to continue."))
            return
        }
        guard CloudflareAccount.isValidID(accountID) else {
            shell.presentError(CloudflareAPIError.api(
                "The configured account ID is missing or invalid. Enter the 32-character Cloudflare account ID that owns this account token, then reconnect or refresh."
            ))
            return
        }

        isAuthenticating = true
        defer { isAuthenticating = false }

        do {
            let credentials = StoredCredentials(token: token, accountID: accountID)
            try await startSession(credentials, token: token, isNew: true, preferredZoneID: preferredZoneID)
            tokenInput = ""
        } catch {
            shell.presentError(error)
        }
    }

    func signInWithOAuth(preferredZoneID: String) async {
        guard isAuthorizingWithOAuth == false else { return }
        isAuthorizingWithOAuth = true
        defer { isAuthorizingWithOAuth = false }

        do {
            let request = try OAuthAuthorizationRequest(scopes: Array(oauthPermissions.scopes))
            let code = try request.authorizationCode(from: await authorizer.authorize(request))
            let tokens = try await oauthClient.exchange(code: code, codeVerifier: request.codeVerifier)
            try await tokenManager.save(tokens)
            try await signIn(with: tokens, preferredZoneID: preferredZoneID)
        } catch {
            shell.presentError(error)
        }
    }

    private func signIn(with tokens: OAuthTokenPayload, preferredZoneID: String) async throws {
        async let displayName = oauthClient.fetchDisplayName(accessToken: tokens.accessToken)

        let sessionID = await workspace.api.startSession(token: tokens.accessToken, isRefreshable: true)
        let account: CloudflareAccount
        do {
            guard let first = try await workspace.api.listAccounts().first else {
                throw CloudflareAPIError.api("Cloudflare OAuth succeeded, but no accessible account was returned.")
            }
            account = first
        } catch {
            await workspace.api.endSession(sessionID)
            _ = try? await tokenManager.removeTokens()
            throw error
        }

        let credentials = StoredCredentials(
            token: "",
            accountID: account.id,
            method: .oauth,
            oauthAccountName: await displayName ?? account.name
        )
        try await startSession(
            credentials,
            token: tokens.accessToken,
            grantedScopes: tokens.grantedScopes,
            isNew: true,
            preferredZoneID: preferredZoneID
        )
    }

    /// Verifies `token` with Cloudflare, then opens the workspace.
    private func startSession(
        _ credentials: StoredCredentials,
        token: String,
        grantedScopes: [String] = [],
        isNew: Bool = false,
        preferredZoneID: String
    ) async throws {
        let isOAuth = credentials.method == .oauth
        let sessionID = await workspace.api.startSession(token: token, isRefreshable: isOAuth)

        let verification: TokenVerification
        do {
            verification = isOAuth ? .oauth : try await workspace.api.verifyToken(accountID: credentials.accountID)
        } catch {
            await workspace.api.endSession(sessionID)
            throw error
        }

        workspace.begin(AccountSession(
            id: sessionID,
            accountID: credentials.accountID,
            method: credentials.method,
            oauthAccountName: credentials.oauthAccountName,
            oauthGrantedScopes: grantedScopes,
            tokenVerification: verification
        ))
        // Save before anything else suspends, so signing out right away also removes what is saved here.
        if isNew {
            save(credentials)
        }
        await workspace.perform {
            try await workspace.loadZones(preferredZoneID: preferredZoneID)
        }
    }

    /// The session works even when saving fails. The user only has to sign in again next time.
    private func save(_ credentials: StoredCredentials) {
        do {
            try credentialStore.save(credentials)
        } catch {
            shell.presentError(error)
        }
    }

    // MARK: - Sign out

    /// Signs out on this device at once, even when offline, and then revokes OAuth tokens.
    func signOut() async {
        guard let session else { return }
        workspace.end()
        accountIDInput = ""
        tokenInput = ""

        do {
            try credentialStore.delete()
            let tokens = try await tokenManager.removeTokens()
            await workspace.api.endSession(session.id)
            if let tokens, session.method == .oauth {
                await oauthClient.revoke(tokens)
            }
        } catch {
            await workspace.api.endSession(session.id)
            shell.presentError(CloudflareAPIError.api("""
            Signed out locally, but failed to remove saved credentials.

            \(error.localizedDescription)
            """))
        }
    }

    /// Some Cloudflare products answer 401 when the token is valid but not allowed to use them. The session
    /// only ends when Cloudflare rejects the token itself. Returns whether it ended.
    private func endSessionIfRejected() async -> Bool {
        if let sessionCheck {
            return await sessionCheck.value
        }
        guard let session else { return true }

        let check = Task {
            guard await isTokenRejected(session) else { return false }
            if self.session?.id == session.id {
                endRejectedSession(session)
            }
            return true
        }
        sessionCheck = check
        defer { sessionCheck = nil }
        return await check.value
    }

    /// Without a clear answer, for example while offline, the session stays.
    private func isTokenRejected(_ session: AccountSession) async -> Bool {
        do {
            switch session.method {
            case .accountToken:
                return try await workspace.api.verifyToken(accountID: session.accountID).status != .active
            case .oauth:
                _ = try await workspace.api.listAccounts()
                return false
            }
        } catch {
            return error as? CloudflareAPIError == .unauthorized
        }
    }

    /// The saved copy of the token stays until the user signs in again or out.
    private func endRejectedSession(_ session: AccountSession) {
        workspace.end()
        if session.method == .accountToken {
            accountIDInput = session.accountID
        }
        shell.presentError(CloudflareAPIError.api(
            "Your Cloudflare authorization is no longer valid. Please sign in again."
        ))

        let api = workspace.api
        Task { await api.endSession(session.id) }
    }
}
