import SwiftUI

struct RulesCenterView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(RulesViewModel.self) private var rules

    var body: some View {
        let phaseCount = CloudflareRulesetPhase.allCases.count

        List {
            Section("Rules & Policies") {
                if let zone = workspace.selectedZone {
                    LabeledContent("Active Site", value: zone.name)
                }
                LabeledContent("Phases", value: phaseCount.formatted())
                LabeledContent("Loaded", value: rules.loadedPhaseCount.formatted())
                LabeledContent("Pending", value: (phaseCount - rules.loadedPhaseCount).formatted())

                Text("Open the section that matches the job you are doing. Each rules phase loads its own API response only after you enter it.")
                    .footnoteStyle()
            }

            phaseSection(
                "Traffic Protection",
                introduction: "Use these phases when you need to block, challenge, or rate-limit incoming traffic.",
                phases: CloudflareRulesetPhase.protection
            )
            phaseSection(
                "Routing & Delivery",
                introduction: "Use these phases when you need to steer requests, tune cache behavior, or change origin handling.",
                phases: CloudflareRulesetPhase.delivery
            )
        }
        .navigationTitle("Rules & Policies")
    }

    private func phaseSection(
        _ title: LocalizedStringResource,
        introduction: LocalizedStringResource,
        phases: [CloudflareRulesetPhase]
    ) -> some View {
        Section {
            Text(introduction)
                .footnoteStyle()

            ForEach(phases) { phase in
                NavigationLink {
                    RulesPhaseView(phase: phase)
                } label: {
                    RulesPhaseRow(phase: phase, state: rules.state(for: phase))
                }
            }
        } header: {
            Text(title)
        }
    }
}

private struct RulesPhaseRow: View {
    let phase: CloudflareRulesetPhase
    let state: RulesPhaseState

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: phase.systemImage)
                .font(.headline)
                .foregroundStyle(style.iconTint)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 6) {
                Text(phase.title)
                    .font(.subheadline.weight(.semibold))
                Text(phase.subtitle)
                    .footnoteStyle()

                Group {
                    if let ruleset = state.ruleset {
                        Text("\(ruleset.rules.count) rules · \(ruleset.enabledRuleCount) enabled")
                    } else if let errorMessage = state.errorMessage {
                        Text(errorMessage)
                    } else {
                        Text("Opens a dedicated phase view and loads this ruleset only.")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            }

            Spacer(minLength: 0)

            StatusBadge(title: style.badge, tint: style.badgeTint)
        }
    }

    private var style: (badge: String, badgeTint: Color, iconTint: Color) {
        switch state {
        case .notLoaded:
            ("On Demand", .blue, .secondary)
        case .loaded(let ruleset?) where ruleset.rules.isEmpty == false:
            ("Loaded", .green, .blue)
        case .loaded:
            ("Empty", .orange, .secondary)
        case .failed:
            ("Error", .red, .red)
        }
    }
}
