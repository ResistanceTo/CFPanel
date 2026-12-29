import SwiftUI

private struct MetadataBadge: View {
    let title: String
    let systemImage: String
    let tint: Color

    var body: some View {
        Label {
            Text(title)
                .lineLimit(1)
        } icon: {
            Image(systemName: systemImage)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(tint)
        .accessibilityElement(children: .combine)
    }
}

struct KVNamespaceRow: View {
    let namespace: KVNamespace

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                Text(namespace.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 0)

                MetadataBadge(
                    title: namespace.supportsURLEncoding == true ? "Encoded" : "Standard",
                    systemImage: namespace.supportsURLEncoding == true ? "checkmark.seal" : "doc.plaintext",
                    tint: namespace.supportsURLEncoding == true ? .green : .blue
                )
            }

            Text(namespace.id.middleEllipsizedToken)
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.vertical, 4)
    }
}

struct R2BucketRow: View {
    let bucket: R2Bucket

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(bucket.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text([bucket.locationTitle, bucket.storageClassTitle].joined(separator: "  ·  "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                if let jurisdiction = bucket.jurisdictionTitle {
                    MetadataBadge(title: jurisdiction, systemImage: "globe", tint: .green)
                }
            }

            if let creationDate = bucket.creationDate {
                Text("Created \(creationDate.shortDateTime)")
                    .footnoteStyle()
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }
}

struct D1DatabaseRow: View {
    let database: D1Database

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(database.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("\(database.regionTitle)  ·  \(database.versionTitle)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                if let tableCount = database.tableCount {
                    MetadataBadge(
                        title: "\(tableCount) tables",
                        systemImage: "tablecells",
                        tint: .blue
                    )
                }
            }

            if let fileSize = database.fileSize {
                Text(fileSize.bytesFormatted)
                    .footnoteStyle()
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }
}

struct QueueRow: View {
    let queue: CloudflareQueue

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(queue.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("\(queue.consumers.count) consumers  ·  \(queue.producers.count) producers")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                MetadataBadge(
                    title: queue.delayTitle,
                    systemImage: queue.deliveryDelay == 0 ? "clock.badge.checkmark" : "clock.badge.exclamationmark",
                    tint: .orange
                )
            }

            Text("Retention \(queue.retentionTitle)")
                .footnoteStyle()
                .lineLimit(1)
        }
        .padding(.vertical, 4)
    }
}

struct VectorizeIndexRow: View {
    let index: VectorizeIndex

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(index.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)

            Text(index.configSummary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            if let modifiedOn = index.modifiedOn {
                Text("Updated \(modifiedOn.shortDateTime)")
                    .footnoteStyle()
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }
}

struct HyperdriveConfigRow: View {
    let config: HyperdriveConfig

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(config.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)

            Text(config.originSummary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            Text(config.cachingSummary)
                .footnoteStyle()
                .lineLimit(2)
        }
        .padding(.vertical, 4)
    }
}
