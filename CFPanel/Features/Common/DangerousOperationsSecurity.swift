import Foundation
import LocalAuthentication

enum DangerousOperationsSettings {
    /// Kept on this device. Syncing it would reveal delete controls on other trusted devices.
    static let advancedModeStorageKey = "advanced_dangerous_mode_enabled"
}

/// Thrown when the user dismisses the Face ID or passcode prompt.
nonisolated struct DangerousActionCancelled: Error {}

enum DangerousActionAuthorizer {
    /// Requires Face ID, Touch ID, or the device passcode.
    static func authorize(reason: String) async throws {
        let context = LAContext()
        var policyError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &policyError) else {
            throw CloudflareAPIError.api(
                policyError?.localizedDescription
                    ?? "Device authentication is unavailable. Configure Face ID, Touch ID, or a device passcode before using dangerous operations."
            )
        }

        do {
            guard try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) else {
                throw DangerousActionCancelled()
            }
        } catch let error as LAError where [.userCancel, .appCancel, .systemCancel].contains(error.code) {
            throw DangerousActionCancelled()
        }
    }
}
