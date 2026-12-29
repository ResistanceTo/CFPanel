import SwiftUI

struct WorkerConfigurationView: View {
    @Environment(WorkersViewModel.self) private var workers
    let scriptName: String

    @State private var loader = ScreenLoader<WorkerConfigurationSnapshot>()

    var body: some View {
        List {
            Section("Script") {
                LabeledContent("Script", value: scriptName)
            }

            OperationalNotesSection(notes: loader.value?.operationalNotes ?? [])
            MessageSection(message: loader.errorMessage)

            Section("Runtime Config") {
                if let settings = loader.value?.settings {
                    configuration(settings)
                } else if loader.isLoading {
                    ProgressView("Loading Runtime Config")
                } else {
                    Text("Runtime configuration unavailable for this token.")
                        .foregroundStyle(.secondary)
                }
            }

            schedulesSection

            if let settings = loader.value?.settings {
                advancedSection(settings)
            }
        }
        .navigationTitle("Runtime Config")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    @ViewBuilder
    private func configuration(_ settings: WorkerScriptSettings) -> some View {
        if let compatibilityDate = settings.compatibilityDate?.nonEmpty {
            LabeledContent("Compatibility Date", value: compatibilityDate)
        }
        if let usageModel = settings.usageModel?.nonEmpty {
            LabeledContent("Usage Model", value: usageModel)
        }
        if let logpush = settings.logpush {
            LabeledContent("Logpush", value: logpush ? "Enabled" : "Disabled")
        }
        if let tags = settings.tags, tags.isEmpty == false {
            LabeledContent("Tags", value: tags.joined(separator: ", "))
        }
        if let flags = settings.compatibilityFlags, flags.isEmpty == false {
            CodeText(text: flags.joined(separator: ", "))
                .foregroundStyle(.secondary)
        }
        if let bindingTypeSummary = settings.bindingTypeSummary {
            LabeledContent("Bindings", value: bindingTypeSummary)
        }
        ForEach(settings.sortedBindings) { binding in
            WorkerBindingRow(binding: binding)
        }
        ForEach(settings.tailConsumers ?? [], id: \.self) { consumer in
            VStack(alignment: .leading, spacing: 4) {
                Text(consumer.service ?? "Tail Consumer")
                    .font(.subheadline.weight(.semibold))
                Text([consumer.environment, consumer.namespace].compactMap(\.self).joined(separator: "  ·  "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }

    private var schedulesSection: some View {
        Section("Cron Triggers") {
            if let schedules = loader.value?.schedules {
                if schedules.isEmpty {
                    Text("No cron triggers configured.")
                        .foregroundStyle(.secondary)
                }
                ForEach(schedules) { schedule in
                    CodeText(text: schedule.cron)
                }
            } else if loader.isLoading {
                ProgressView("Loading Cron Triggers")
            } else {
                Text("Cron trigger details unavailable for this token.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func advancedSection(_ settings: WorkerScriptSettings) -> some View {
        let fields: [(title: LocalizedStringResource, value: JSONValue?)] = [
            ("Limits", settings.limits),
            ("Placement", settings.placement),
            ("Observability", settings.observability)
        ]

        Section("Advanced") {
            if fields.allSatisfy({ $0.value == nil }) {
                Text("No advanced configuration returned.")
                    .foregroundStyle(.secondary)
            }
            ForEach(fields.indices, id: \.self) { index in
                if let value = fields[index].value {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(fields[index].title)
                            .font(.subheadline.weight(.semibold))
                        CodeText(text: value.prettyPrintedString)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func load() async {
        await loader.load { try await workers.loadConfiguration(of: scriptName) }
    }
}
