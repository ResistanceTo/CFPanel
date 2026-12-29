import SwiftUI

/// Where a rule lives, for rules that can be changed. Rules of managed rulesets are read-only.
struct RuleLocation: Hashable {
    let phase: CloudflareRulesetPhase
    let rulesetID: String
}

extension CloudflareRule {
    /// Title and expression, to recognize the rule before changing it.
    var confirmationText: String {
        [displayTitle, expression].compactMap(\.self).joined(separator: "\n")
    }
}

struct RuleRow: View {
    let rule: CloudflareRule

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(rule.displayTitle)
                        .font(.subheadline.weight(.semibold))
                    Text(rule.actionTitle)
                        .footnoteStyle()
                }

                Spacer(minLength: 0)

                StatusBadge(title: rule.isEnabled ? "Enabled" : "Disabled", tint: rule.isEnabled ? .green : .orange)
            }

            if let expression = rule.expression {
                Text(expression)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            if let summary = rule.actionParametersSummary {
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

struct RuleDetailView: View {
    @Environment(RulesViewModel.self) private var rules
    let location: RuleLocation?

    @State private var rule: CloudflareRule
    @State private var action = ScreenAction()
    @State private var rawJSON: RawJSONPayload?
    @State private var isConfirmingDisable = false

    init(rule: CloudflareRule, location: RuleLocation? = nil) {
        self.location = location
        _rule = State(initialValue: rule)
    }

    var body: some View {
        List {
            ruleSection

            if let location {
                Section("Management") {
                    LabeledContent("Phase", value: location.phase.title)
                    Button(rule.isEnabled ? "Disable Rule" : "Enable Rule") {
                        if rule.isEnabled {
                            isConfirmingDisable = true
                        } else {
                            setEnabled(true, in: location)
                        }
                    }
                    .disabled(action.isRunning)
                }
            }

            MessageSection(message: action.message)

            if let description = rule.description {
                Section("Description") {
                    Text(description)
                }
            }

            if let expression = rule.expression {
                Section("Expression") {
                    Text(expression)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                }
            }

            if let actionParameters = rule.actionParameters {
                Section("Action Parameters") {
                    CodeText(text: actionParameters.prettyPrintedString)
                }
            }

            Section("Raw") {
                Button("View Raw Rule JSON") {
                    rawJSON = RawJSONPayload(title: rule.displayTitle, json: rule.rawValue)
                }
            }
        }
        .navigationTitle(rule.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $rawJSON) { payload in
            RawJSONView(payload: payload)
        }
        .countdownConfirmationDialog(
            "Disable this rule?",
            isPresented: $isConfirmingDisable,
            message: rule.confirmationText,
            actionTitle: "Disable Rule"
        ) {
            if let location {
                setEnabled(false, in: location)
            }
        }
    }

    private var ruleSection: some View {
        Section("Rule") {
            LabeledContent("Action", value: rule.actionTitle)
            LabeledContent("Status", value: rule.isEnabled ? "Enabled" : "Disabled")
            if let ref = rule.ref {
                LabeledContent("Reference", value: ref)
            }
            if let version = rule.version {
                LabeledContent("Version", value: version)
            }
            if let categories = rule.categoriesTitle {
                LabeledContent("Categories", value: categories)
            }
            if let lastUpdated = rule.lastUpdated {
                LabeledContent("Last Updated", value: lastUpdated.shortDateTime)
            }
        }
    }

    private func setEnabled(_ enabled: Bool, in location: RuleLocation) {
        Task {
            await action.run {
                if enabled == false {
                    try await DangerousActionAuthorizer.authorize(
                        reason: "Confirm disabling rule \(rule.displayTitle)."
                    )
                }
                rule = try await rules.setEnabled(
                    enabled,
                    rule: rule,
                    rulesetID: location.rulesetID,
                    phase: location.phase
                )
                return rule.isEnabled ? "Rule enabled." : "Rule disabled."
            }
        }
    }
}

struct RulesetSection: View {
    let ruleset: CloudflareRuleset
    @State private var rawJSON: RawJSONPayload?

    var body: some View {
        Section("Ruleset") {
            LabeledContent("Name", value: ruleset.name)
            if let description = ruleset.description?.nonEmpty {
                LabeledContent("Description", value: description)
            }
            if let kind = ruleset.kind?.nonEmpty {
                LabeledContent("Kind", value: kind.humanized)
            }
            if let version = ruleset.version {
                LabeledContent("Version", value: version)
            }
            LabeledContent("Rules", value: ruleset.rules.count.formatted())
            LabeledContent("Enabled", value: ruleset.enabledRuleCount.formatted())
            if ruleset.enabledRuleCount < ruleset.rules.count {
                LabeledContent("Disabled", value: (ruleset.rules.count - ruleset.enabledRuleCount).formatted())
            }
            if let lastUpdated = ruleset.lastUpdated {
                LabeledContent("Last Updated", value: lastUpdated.shortDateTime)
            }

            Button("View Raw Ruleset JSON") {
                rawJSON = RawJSONPayload(title: ruleset.name, json: ruleset.rawValue)
            }
            .sheet(item: $rawJSON) { payload in
                RawJSONView(payload: payload)
            }
        }
    }
}

/// A ruleset that an `execute` rule runs. Loaded on demand, because managed rulesets are large.
struct ReferencedRulesetView: View {
    @Environment(RulesViewModel.self) private var rules
    let title: String
    let rulesetID: String

    @State private var loader = ScreenLoader<CloudflareRuleset>()

    var body: some View {
        List {
            Section("Reference") {
                LabeledContent("Title", value: title)
                IdentifierRow("Ruleset ID", value: rulesetID)
            }

            if let ruleset = loader.value {
                RulesetSection(ruleset: ruleset)

                Section("Rules") {
                    if ruleset.rules.isEmpty {
                        Text("This referenced ruleset has no rules.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(ruleset.rules) { rule in
                        NavigationLink {
                            RuleDetailView(rule: rule)
                        } label: {
                            RuleRow(rule: rule)
                        }
                    }
                }
            } else if loader.isLoading {
                Section("Status") {
                    ProgressView("Loading Referenced Ruleset")
                }
            }

            MessageSection(message: loader.errorMessage)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        await loader.load { try await rules.loadRuleset(id: rulesetID) }
    }
}
