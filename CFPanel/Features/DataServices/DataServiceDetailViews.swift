import SwiftUI

/// Shows a resource from its catalog at once, then replaces it with the full version from Cloudflare.
private struct ResourceDetailView<Resource, Content: View>: View {
    let title: String
    let rawValue: (Resource) -> JSONValue
    let load: (Resource) async throws -> Resource
    let content: (Resource) -> Content

    private let summary: Resource
    @State private var loader = ScreenLoader<Resource>()

    init(
        _ summary: Resource,
        title: String,
        rawValue: @escaping (Resource) -> JSONValue,
        load: @escaping (Resource) async throws -> Resource,
        @ViewBuilder content: @escaping (Resource) -> Content
    ) {
        self.summary = summary
        self.title = title
        self.rawValue = rawValue
        self.load = load
        self.content = content
    }

    var body: some View {
        let resource = loader.value ?? summary

        List {
            content(resource)
            MessageSection(message: loader.errorMessage)
            if loader.isLoadingInitially {
                Section {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                }
            }
            Section("Raw JSON") {
                CodeText(text: rawValue(resource).prettyPrintedString)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await loader.load { try await load(summary) } }
        .refreshable { await loader.load { try await load(summary) } }
    }
}

struct R2BucketView: View {
    @Environment(DataServicesViewModel.self) private var services
    let bucket: R2Bucket

    var body: some View {
        ResourceDetailView(bucket, title: bucket.name, rawValue: \.rawValue, load: services.loadBucket) { bucket in
            Section("Bucket") {
                LabeledContent("Name", value: bucket.name)
                LabeledContent("Location", value: bucket.locationTitle)
                LabeledContent("Storage Class", value: bucket.storageClassTitle)
                if let jurisdiction = bucket.jurisdictionTitle {
                    LabeledContent("Jurisdiction", value: jurisdiction)
                }
                if let creationDate = bucket.creationDate {
                    LabeledContent("Created", value: creationDate.shortDateTime)
                }
            }
        }
    }
}

struct D1DatabaseView: View {
    @Environment(DataServicesViewModel.self) private var services
    let database: D1Database

    var body: some View {
        ResourceDetailView(
            database,
            title: database.name,
            rawValue: \.rawValue,
            load: services.loadDatabase
        ) { database in
            Section("Database") {
                LabeledContent("Name", value: database.name)
                IdentifierRow("ID", value: database.id)
                LabeledContent("Version", value: database.versionTitle)
                LabeledContent("Region", value: database.regionTitle)
                if let createdAt = database.createdAt {
                    LabeledContent("Created", value: createdAt.shortDateTime)
                }
            }

            Section("Storage") {
                if let tableCount = database.tableCount {
                    LabeledContent("Tables", value: tableCount.formatted())
                }
                if let fileSize = database.fileSize {
                    LabeledContent("Size", value: fileSize.bytesFormatted)
                }
                if database.tableCount == nil, database.fileSize == nil {
                    Text("No storage metrics returned.")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct QueueView: View {
    @Environment(DataServicesViewModel.self) private var services
    let queue: CloudflareQueue

    var body: some View {
        ResourceDetailView(queue, title: queue.name, rawValue: \.rawValue, load: services.loadQueue) { queue in
            Section("Queue") {
                LabeledContent("Name", value: queue.name)
                IdentifierRow("ID", value: queue.id)
                LabeledContent("Delivery Delay", value: queue.delayTitle)
                LabeledContent("Retention", value: queue.retentionTitle)
                if let createdOn = queue.createdOn {
                    LabeledContent("Created", value: createdOn.shortDateTime)
                }
                if let modifiedOn = queue.modifiedOn {
                    LabeledContent("Updated", value: modifiedOn.shortDateTime)
                }
            }

            Section("Consumers") {
                if queue.consumers.isEmpty {
                    Text("No consumers returned.")
                        .foregroundStyle(.secondary)
                }
                ForEach(queue.consumers, id: \.self) { consumer in
                    row(for: consumer)
                }
            }

            Section("Producers") {
                if queue.producers.isEmpty {
                    Text("No producers returned.")
                        .foregroundStyle(.secondary)
                }
                ForEach(queue.producers, id: \.self) { producer in
                    LabeledContent(producer.title, value: producer.type?.humanized ?? "")
                }
            }
        }
    }

    private func row(for consumer: CloudflareQueue.Consumer) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(consumer.title)
                        .font(.subheadline.weight(.semibold))
                    Text(consumer.typeTitle)
                        .footnoteStyle()
                }

                Spacer(minLength: 0)

                if let batchSize = consumer.settings?.batchSize {
                    Text("\(batchSize) batch")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.blue)
                }
            }
            .lineLimit(1)

            if let details = consumer.details.nonEmpty {
                Text(details)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

struct VectorizeIndexView: View {
    @Environment(DataServicesViewModel.self) private var services
    let index: VectorizeIndex

    @State private var metadataIndexes = ScreenLoader<[VectorizeMetadataIndex]>()

    var body: some View {
        ResourceDetailView(index, title: index.name, rawValue: \.rawValue, load: { index in
            // The two lists need the same permission but fail separately.
            async let metadata: Void = metadataIndexes.load { try await services.loadMetadataIndexes(of: index) }
            let detail = try await services.loadIndex(index)
            await metadata
            return detail
        }) { index in
            Section("Index") {
                LabeledContent("Name", value: index.name)
                if let description = index.description?.nonEmpty {
                    LabeledContent("Description", value: description)
                }
                if let dimensions = index.dimensions {
                    LabeledContent("Dimensions", value: dimensions.formatted())
                }
                if let metric = index.metric {
                    LabeledContent("Metric", value: metric)
                }
                if let preset = index.preset {
                    LabeledContent("Preset", value: preset)
                }
                if let createdOn = index.createdOn {
                    LabeledContent("Created", value: createdOn.shortDateTime)
                }
                if let modifiedOn = index.modifiedOn {
                    LabeledContent("Updated", value: modifiedOn.shortDateTime)
                }
            }

            Section("Metadata Indexes") {
                if let indexes = metadataIndexes.value, indexes.isEmpty == false {
                    ForEach(indexes) { metadataIndex in
                        LabeledContent(metadataIndex.propertyName, value: metadataIndex.typeTitle)
                    }
                } else if metadataIndexes.isLoading == false {
                    Text(metadataIndexes.errorMessage ?? String(localized: "No metadata indexes returned."))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct HyperdriveConfigView: View {
    @Environment(DataServicesViewModel.self) private var services
    let config: HyperdriveConfig

    var body: some View {
        ResourceDetailView(config, title: config.name, rawValue: \.rawValue, load: services.loadConfig) { config in
            Section("Configuration") {
                LabeledContent("Name", value: config.name)
                IdentifierRow("ID", value: config.id)
                LabeledContent("Caching", value: config.cachingSummary)
                if let limit = config.originConnectionLimit {
                    LabeledContent("Origin Connection Limit", value: limit.formatted())
                }
                if let createdOn = config.createdOn {
                    LabeledContent("Created", value: createdOn.shortDateTime)
                }
                if let modifiedOn = config.modifiedOn {
                    LabeledContent("Updated", value: modifiedOn.shortDateTime)
                }
            }

            Section("Origin") {
                if let host = config.host {
                    IdentifierRow("Host", value: host)
                }
                if let port = config.port {
                    LabeledContent("Port", value: String(port))
                }
                if let database = config.database {
                    LabeledContent("Database", value: database)
                }
                if let user = config.user {
                    LabeledContent("User", value: user)
                }
                if let scheme = config.scheme {
                    LabeledContent("Scheme", value: scheme)
                }
                LabeledContent("Access Protected", value: config.usesAccessProtectedOrigin ? "Yes" : "No")
            }

            if let mTLS = config.mTLS {
                Section("Security") {
                    CodeText(text: mTLS.prettyPrintedString)
                }
            }
        }
    }
}
