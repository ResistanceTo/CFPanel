import SwiftUI

/// Turns Under Attack Mode on or off after a confirmation.
struct UnderAttackModeControl: View {
    @Environment(Workspace.self) private var workspace
    @Environment(SecurityViewModel.self) private var security
    @State private var pendingState: Bool?

    private var isEnabled: Bool {
        security.isUnderAttackModeEnabled == true
    }

    /// Until the state is read, the button could offer the opposite of what the user needs. When it cannot be
    /// read, turning the mode on must still be possible: this is the control for an attack in progress.
    private var isReady: Bool {
        security.isUnderAttackModeEnabled != nil || security.loadFailure != nil
    }

    var body: some View {
        Button {
            pendingState = isEnabled == false
        } label: {
            Label(
                isEnabled ? "Disable Under Attack Mode" : "Enable Under Attack Mode",
                systemImage: isEnabled ? "shield.lefthalf.filled" : "shield"
            )
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(isEnabled ? .orange : .red)
        .disabled(security.isPerformingAction || isReady == false)
        .sensoryFeedback(trigger: security.isUnderAttackModeEnabled) { old, new in
            guard old != nil, let new else { return nil }
            return new ? .warning : .success
        }
        .countdownConfirmationDialog(
            pendingState == true ? "Enable Under Attack Mode?" : "Disable Under Attack Mode?",
            presenting: $pendingState,
            message: confirmationMessage,
            actionTitle: pendingState == true ? "Enable Now" : "Disable Now",
            role: pendingState == true ? .destructive : nil
        ) { enabled in
            Task { await security.setUnderAttackMode(enabled) }
        }
    }

    private func confirmationMessage(enabling: Bool) -> String {
        let enabled = String(localized: "Enabled")
        let disabled = security.isUnderAttackModeEnabled == nil
            ? String(localized: "Unknown")
            : String(localized: "Disabled")
        return DangerousOperationMessage.liveChange(
            resource: "Under Attack Mode",
            name: workspace.selectedZone?.name ?? "the active site",
            from: enabling ? disabled : enabled,
            to: enabling ? enabled : disabled,
            impact: enabling
                ? "Cloudflare will immediately apply stronger visitor challenges. Real users may see additional checks."
                : "Cloudflare will restore the previous security posture immediately."
        )
    }
}
