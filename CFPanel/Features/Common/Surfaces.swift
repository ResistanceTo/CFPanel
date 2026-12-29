import SwiftUI

extension View {
    /// A card on a grouped background.
    func surfaceCard() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(.background, in: .rect(cornerRadius: 24))
    }

    /// A row or tile inside a card.
    func insetCard(tint: Color? = nil) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
                tint.map { AnyShapeStyle($0.opacity(0.10)) } ?? AnyShapeStyle(.quinary),
                in: .rect(cornerRadius: 16)
            )
    }

    /// Text that explains the controls around it.
    func footnoteStyle() -> some View {
        font(.footnote)
            .foregroundStyle(.secondary)
    }
}

/// A labelled number in a summary.
struct StatPill: View {
    let title: LocalizedStringResource
    let value: String
    var tint: Color?
    var systemImage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)

            Text(value)
                .font(.headline)
                .foregroundStyle(tint ?? .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
        }
        .insetCard(tint: tint)
        .accessibilityElement(children: .combine)
    }
}

struct StatusBadge: View {
    let title: String
    let tint: Color

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(tint.opacity(0.12), in: .capsule)
    }
}

/// An ID, hostname, or other technical value that must stay on one line.
struct IdentifierRow: View {
    let title: LocalizedStringResource
    let value: String

    init(_ title: LocalizedStringResource, value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        LabeledContent {
            Text(value)
                .font(.system(.body, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .truncationMode(.middle)
        } label: {
            Text(title)
        }
    }
}

struct CompactNavigationRow: View {
    /// Increased while the row is selected in the iPad sidebar, where blue on blue would be unreadable.
    @Environment(\.backgroundProminence) private var backgroundProminence

    let title: LocalizedStringResource
    let subtitle: LocalizedStringResource
    let systemImage: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(subtitle)
                    .footnoteStyle()
                    .lineLimit(2)
            }
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(backgroundProminence == .increased ? Color.white : Color.blue)
        }
    }
}

struct OperationalNoteRow: View {
    let note: OperationalNote

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: style.systemImage)
                .foregroundStyle(style.tint)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 4) {
                Text(note.title)
                    .font(.subheadline.weight(.semibold))
                Text(note.message)
                    .footnoteStyle()
            }
        }
        .padding(.vertical, 2)
    }

    private var style: (systemImage: String, tint: Color) {
        switch note.severity {
        case .critical: ("exclamationmark.octagon.fill", .red)
        case .warning: ("exclamationmark.triangle.fill", .orange)
        case .info: ("info.circle.fill", .blue)
        }
    }
}

/// Hidden when there is nothing to point out.
struct OperationalNotesSection: View {
    let notes: [OperationalNote]

    var body: some View {
        if notes.isEmpty == false {
            Section("Operational Notes") {
                ForEach(notes) { OperationalNoteRow(note: $0) }
            }
        }
    }
}

/// A section with one message. Hidden without a message.
/// Says that something could not be loaded or refreshed. Shows nothing without a message.
struct FailureLabel: View {
    let message: String?

    var body: some View {
        if let message {
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.footnote)
                .foregroundStyle(.orange)
        }
    }
}

struct MessageSection: View {
    let title: LocalizedStringResource
    let message: String?

    init(_ title: LocalizedStringResource = "Status", message: String?) {
        self.title = title
        self.message = message
    }

    var body: some View {
        if let message {
            Section(title) {
                Text(message)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct CodeText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(.footnote, design: .monospaced))
            .textSelection(.enabled)
    }
}

/// The complete JSON of a resource, shown as a sheet.
struct RawJSONPayload: Identifiable {
    let id = UUID()
    let title: String
    let json: JSONValue
}

struct RawJSONView: View {
    let payload: RawJSONPayload

    var body: some View {
        NavigationStack {
            ScrollView {
                CodeText(text: payload.json.prettyPrintedString)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(payload.title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// A menu entry with an explanation below its title.
struct DetailedMenuRow: View {
    let title: LocalizedStringResource
    let detail: LocalizedStringResource

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            Text(detail)
                .footnoteStyle()
        }
        .padding(.vertical, 2)
    }
}
