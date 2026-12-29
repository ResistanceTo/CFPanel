import AuthenticationServices
import UIKit

/// Shows Cloudflare's sign-in page and returns the URL it calls back with.
final class OAuthAuthorizer: NSObject {
    private var webSession: ASWebAuthenticationSession?
    private var continuation: CheckedContinuation<URL, any Error>?

    func authorize(_ request: OAuthAuthorizationRequest) async throws -> URL {
        finish(.failure(CancellationError()))

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation

            let session = makeSession(url: request.url) { [weak self] result in
                Task { @MainActor in self?.finish(result) }
            }
            session.presentationContextProvider = self
            webSession = session

            if session.start() == false {
                finish(.failure(CloudflareAPIError.api("The Cloudflare sign-in page could not be opened.")))
            }
        }
    }

    private func makeSession(
        url: URL,
        completion: @escaping @Sendable (Result<URL, any Error>) -> Void
    ) -> ASWebAuthenticationSession {
        let handler: ASWebAuthenticationSession.CompletionHandler = { @Sendable callbackURL, error in
            if let callbackURL {
                completion(.success(callbackURL))
            } else if let error, (error as? ASWebAuthenticationSessionError)?.code != .canceledLogin {
                completion(.failure(error))
            } else {
                completion(.failure(CancellationError()))
            }
        }

        if #available(iOS 17.4, *) {
            return ASWebAuthenticationSession(
                url: url,
                callback: .customScheme(OAuthConfig.callbackScheme),
                completionHandler: handler
            )
        }
        return ASWebAuthenticationSession(
            url: url,
            callbackURLScheme: OAuthConfig.callbackScheme,
            completionHandler: handler
        )
    }

    /// The session can report a failed start and then call back, but a continuation resumes only once.
    private func finish(_ result: Result<URL, any Error>) {
        continuation?.resume(with: result)
        continuation = nil
        webSession = nil
    }
}

extension OAuthAuthorizer: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let activeScene else {
            preconditionFailure("OAuth sign-in starts from a button, so a window scene exists.")
        }
        return activeScene.keyWindow ?? UIWindow(windowScene: activeScene)
    }
}
