import SwiftUI

extension View {
    /// Asks for confirmation, and only accepts it after a short countdown.
    func countdownConfirmationDialog(
        _ title: LocalizedStringResource,
        isPresented: Binding<Bool>,
        message: String,
        actionTitle: LocalizedStringResource,
        role: ButtonRole? = .destructive,
        action: @escaping () -> Void
    ) -> some View {
        sheet(isPresented: isPresented) {
            CountdownConfirmationSheet(
                title: title,
                message: message,
                actionTitle: actionTitle,
                role: role,
                action: action
            )
        }
    }

    /// Asks for confirmation while `item` has a value.
    func countdownConfirmationDialog<Item: Sendable>(
        _ title: LocalizedStringResource,
        presenting item: Binding<Item?>,
        message: (Item) -> String,
        actionTitle: LocalizedStringResource,
        role: ButtonRole? = .destructive,
        action: @escaping (Item) -> Void
    ) -> some View {
        countdownConfirmationDialog(
            title,
            isPresented: Binding(presenting: item),
            message: item.wrappedValue.map(message) ?? "",
            actionTitle: actionTitle,
            role: role
        ) {
            if let item = item.wrappedValue {
                action(item)
            }
        }
    }
}

private struct CountdownConfirmationSheet: View {
    private static let countdownSeconds = 3

    let title: LocalizedStringResource
    let message: String
    let actionTitle: LocalizedStringResource
    let role: ButtonRole?
    let action: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress = 0.0
    @State private var remainingSeconds = countdownSeconds

    private var canConfirm: Bool {
        remainingSeconds == 0
    }

    private var tint: Color {
        role == .destructive ? .red : .orange
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .font(.headline)
                .foregroundStyle(tint)

                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(6)
                    .textSelection(.enabled)

                ProgressView(value: progress)
                    .tint(tint)
                    .accessibilityLabel("Confirmation countdown progress")

                HStack(spacing: 12) {
                    Button("Cancel", role: .cancel) {
                        dismiss()
                    }
                    .buttonStyle(.bordered)

                    Button(role: role) {
                        // Before dismissing, because dismissal clears the item being confirmed.
                        action()
                        dismiss()
                    } label: {
                        Text(canConfirm ? String(localized: actionTitle) : "\(String(localized: actionTitle)) (\(remainingSeconds))")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(role == .destructive ? .red : .accentColor)
                    .disabled(canConfirm == false)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(20)
            .navigationTitle("Confirm Action")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.height(320), .medium])
        .interactiveDismissDisabled(canConfirm == false)
        .task { await runCountdown() }
    }

    private func runCountdown() async {
        withAnimation(reduceMotion ? nil : .linear(duration: Double(Self.countdownSeconds))) {
            progress = 1
        }
        while remainingSeconds > 0 {
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }
            remainingSeconds -= 1
        }
    }
}
