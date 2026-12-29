import SwiftUI

struct RulesPhaseView: View {
    private struct PendingDeletion {
        let rule: CloudflareRule
        let rulesetID: String
    }

    @Environment(Workspace.self) private var workspace
    @Environment(RulesViewModel.self) private var rules
    @AppStorage(DangerousOperationsSettings.advancedModeStorageKey) private var isDangerousModeEnabled = false
    let phase: CloudflareRulesetPhase

    @State private var action = ScreenAction()
    @State private var pendingDeletion: PendingDeletion?

    var body: some View {
        List {
            Section("Phase") {
                LabeledContent("Name", value: phase.title)
                Text(phase.subtitle)
                    .footnoteStyle()
            }

            MessageSection(message: action.message)

            switch rules.state(for: phase) {
            case .loaded(let ruleset?):
                RulesetSection(ruleset: ruleset)
                rulesSection(ruleset)
                executedRulesetsSection(ruleset)
            case .loaded(nil):
                MessageSection(message: String(localized: "No entry point ruleset is configured for this phase yet."))
            case .failed(let errorMessage):
                Section("Status") {
                    Label("Cloudflare did not return this phase successfully.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(errorMessage)
                        .footnoteStyle()
                }
            case .notLoaded:
                if rules.isRefreshing {
                    Section("Status") {
                        ProgressView("Loading Phase Ruleset")
                    }
                }
            }
        }
        .navigationTitle(phase.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: workspace.selectedZoneID) { await rules.loadPhase(phase) }
        .refreshable { await rules.loadPhase(phase, force: true) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Refresh") {
                    Task { await rules.loadPhase(phase, force: true) }
                }
                .disabled(rules.isRefreshing)
            }
        }
        .countdownConfirmationDialog(
            "Delete this rule?",
            presenting: $pendingDeletion,
            message: \.rule.confirmationText,
            actionTitle: "Delete Rule",
            action: delete
        )
    }

    private func rulesSection(_ ruleset: CloudflareRuleset) -> some View {
        Section("Rules") {
            if ruleset.rules.isEmpty {
                Text("This entry point exists, but it has no rules attached.")
                    .foregroundStyle(.secondary)
            }
            ForEach(ruleset.rules) { rule in
                NavigationLink {
                    RuleDetailView(rule: rule, location: RuleLocation(phase: phase, rulesetID: ruleset.id))
                } label: {
                    RuleRow(rule: rule)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    if isDangerousModeEnabled {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            pendingDeletion = PendingDeletion(rule: rule, rulesetID: ruleset.id)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func executedRulesetsSection(_ ruleset: CloudflareRuleset) -> some View {
        let executeRules = ruleset.rules.filter { $0.executedRulesetID != nil }

        if executeRules.isEmpty == false {
            Section("Executed Rulesets") {
                ForEach(executeRules) { rule in
                    let rulesetID = rule.executedRulesetID ?? ""
                    NavigationLink {
                        ReferencedRulesetView(title: rule.displayTitle, rulesetID: rulesetID)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(rule.displayTitle)
                                .font(.subheadline.weight(.semibold))
                            Text(rulesetID.middleEllipsizedToken)
                                .footnoteStyle()
                            Text("Open this row to load the referenced ruleset only when needed.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }

    private func delete(_ deletion: PendingDeletion) {
        Task {
            await action.run {
                try await DangerousActionAuthorizer.authorize(
                    reason: "Confirm deletion of rule \(deletion.rule.displayTitle)."
                )
                try await rules.delete(deletion.rule, rulesetID: deletion.rulesetID, phase: phase)
                return nil
            }
        }
    }
}
