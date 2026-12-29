import SwiftUI

/// Toggles for a group of on/off zone settings.
struct ZoneToggleSection: View {
    @Environment(ZoneSettingsViewModel.self) private var settings
    let title: LocalizedStringResource
    let toggles: [ZoneToggle]

    init(_ title: LocalizedStringResource, toggles: [ZoneToggle]) {
        self.title = title
        self.toggles = toggles
    }

    var body: some View {
        Section {
            ForEach(toggles) { toggle in
                let state = settings.toggles[toggle]

                VStack(alignment: .leading, spacing: 8) {
                    Toggle(toggle.title, isOn: .remote(state?.isOn ?? false) { isOn in
                        await settings.setToggle(toggle, enabled: isOn)
                    })
                    // A setting that was not read must not look like one that is off.
                    .disabled(state?.isOn == nil)

                    FailureLabel(message: state?.unavailableMessage ?? settings.failure(of: .toggle(toggle)))

                    Text(toggle.description)
                        .footnoteStyle()
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text(title)
        }
    }
}

/// A picker for a setting that is empty until it is loaded.
struct ZoneSettingPicker<Value: Hashable & Sendable>: View {
    let title: LocalizedStringResource
    let value: Value?
    let failure: String?
    let options: [Value]
    let optionTitle: (Value) -> String
    let update: @MainActor (Value) async -> Void

    init(
        _ title: LocalizedStringResource,
        value: Value?,
        failure: String?,
        options: [Value],
        optionTitle: @escaping (Value) -> String,
        update: @escaping @MainActor (Value) async -> Void
    ) {
        self.title = title
        self.value = value
        self.failure = failure
        self.options = options
        self.optionTitle = optionTitle
        self.update = update
    }

    var body: some View {
        if let value {
            Picker(selection: .remote(value, update: update)) {
                ForEach(options, id: \.self) { option in
                    Text(optionTitle(option)).tag(option)
                }
            } label: {
                Text(title)
            }
        } else {
            LabeledContent {
                Text(verbatim: "—")
            } label: {
                Text(title)
            }
        }
        FailureLabel(message: failure)
    }
}
