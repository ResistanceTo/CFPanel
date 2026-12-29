import SwiftUI

struct WorkerVersionDetailView: View {
    @Environment(WorkersViewModel.self) private var workers
    @Environment(\.dismiss) private var dismiss
    let scriptName: String
    let version: WorkerVersion

    @State private var loader = ScreenLoader<WorkerVersionDetail>()

    var body: some View {
        List {
            versionSection
            runtimeSection
            bindingsSection
            if let limits = loader.value?.resources?.runtime?.limits, limits != .null {
                Section("Limits") {
                    CodeText(text: limits.prettyPrintedString)
                }
            }
        }
        .navigationTitle(version.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") { dismiss() }
            }
        }
        .task { await load() }
        .refreshable { await load() }
    }

    private var versionSection: some View {
        Section("Version") {
            LabeledContent("Version", value: version.title)
            IdentifierRow("ID", value: version.id)
            if let createdOn = version.metadata?.createdOn {
                LabeledContent("Created", value: createdOn.shortDateTime)
            }
            if let modifiedOn = version.metadata?.modifiedOn {
                LabeledContent("Updated", value: modifiedOn.shortDateTime)
            }
            if let authorEmail = version.metadata?.authorEmail?.nonEmpty {
                LabeledContent("Author", value: authorEmail)
            }
            if let source = version.metadata?.source?.nonEmpty {
                LabeledContent("Source", value: source.humanized)
            }
            if let startupTime = loader.value?.startupTimeMilliseconds {
                LabeledContent("Startup", value: "\(startupTime) ms")
            }
            if let message = version.annotations?.message?.nonEmpty {
                LabeledContent("Message", value: message)
            }
            if let triggeredBy = version.annotations?.triggeredBy?.nonEmpty {
                LabeledContent("Triggered By", value: triggeredBy.humanized)
            }
        }
    }

    private var runtimeSection: some View {
        Section("Runtime") {
            if let runtime = loader.value?.resources?.runtime {
                if let usageModel = runtime.usageModel?.nonEmpty {
                    LabeledContent("Usage Model", value: usageModel)
                }
                if let compatibilityDate = runtime.compatibilityDate?.nonEmpty {
                    LabeledContent("Compatibility Date", value: compatibilityDate)
                }
                if let flags = runtime.compatibilityFlags, flags.isEmpty == false {
                    CodeText(text: flags.joined(separator: ", "))
                        .foregroundStyle(.secondary)
                }
            } else if loader.isLoading {
                ProgressView("Loading Runtime")
            } else {
                Text(loader.errorMessage ?? String(localized: "Runtime details unavailable."))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var bindingsSection: some View {
        Section("Bindings") {
            if let bindings = loader.value?.resources?.bindings, bindings.isEmpty == false {
                ForEach(bindings) { binding in
                    WorkerBindingRow(binding: binding)
                }
            } else if loader.isLoadingInitially {
                ProgressView("Loading Bindings")
            } else {
                Text("No bindings returned for this version.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func load() async {
        await loader.load { try await workers.loadVersion(version, of: scriptName) }
    }
}

struct WorkerBindingRow: View {
    let binding: WorkerBinding

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 12) {
                Text(binding.name)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                Text(binding.typeTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.blue)
            }
            .lineLimit(1)

            if let summary = binding.summary {
                Text(summary)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}
