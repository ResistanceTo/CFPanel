import SwiftUI

enum DataProduct: CaseIterable, Identifiable {
    case kv
    case r2
    case d1
    case queues
    case vectorize
    case hyperdrive

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .kv: "KV"
        case .r2: "R2"
        case .d1: "D1"
        case .queues: "Queues"
        case .vectorize: "Vectorize"
        case .hyperdrive: "Hyperdrive"
        }
    }

    var subtitle: LocalizedStringResource {
        switch self {
        case .kv: "Namespaces and key previews."
        case .r2: "Buckets and object storage regions."
        case .d1: "Databases, regions, and storage usage."
        case .queues: "Queue topology, producers, and consumers."
        case .vectorize: "Vector indexes and metadata schema."
        case .hyperdrive: "Origin acceleration configs and caching behavior."
        }
    }

    var systemImage: String {
        switch self {
        case .kv: "shippingbox.circle"
        case .r2: "externaldrive"
        case .d1: "cylinder.split.1x2"
        case .queues: "point.3.filled.connected.trianglepath.dotted"
        case .vectorize: "sparkles.rectangle.stack"
        case .hyperdrive: "bolt.horizontal.circle"
        }
    }
}

struct DataServicesView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(DataServicesViewModel.self) private var services

    var body: some View {
        List {
            if let accountID = workspace.accountID {
                Section("Account Context") {
                    IdentifierRow("Account ID", value: accountID)
                }
            }

            productSection("Storage", products: [.kv, .r2, .d1])
            productSection("Pipelines & Specialized Data", products: [.queues, .vectorize, .hyperdrive])
        }
        .navigationTitle("Data Services")
    }

    private func productSection(_ title: LocalizedStringResource, products: [DataProduct]) -> some View {
        Section {
            ForEach(products) { product in
                NavigationLink {
                    catalog(for: product)
                } label: {
                    CompactNavigationRow(
                        title: product.title,
                        subtitle: product.subtitle,
                        systemImage: product.systemImage
                    )
                }
            }
        } header: {
            Text(title)
        }
    }

    @ViewBuilder
    private func catalog(for product: DataProduct) -> some View {
        switch product {
        case .kv:
            DataCatalogView(product, title: "Namespaces", catalog: services.kvNamespaces) {
                KVNamespaceRow(namespace: $0)
            } detail: {
                KVNamespaceView(namespace: $0)
            }
        case .r2:
            DataCatalogView(product, title: "Buckets", catalog: services.r2Buckets) {
                R2BucketRow(bucket: $0)
            } detail: {
                R2BucketView(bucket: $0)
            }
        case .d1:
            DataCatalogView(product, title: "Databases", catalog: services.d1Databases) {
                D1DatabaseRow(database: $0)
            } detail: {
                D1DatabaseView(database: $0)
            }
        case .queues:
            DataCatalogView(product, title: "Queues", catalog: services.queues) {
                QueueRow(queue: $0)
            } detail: {
                QueueView(queue: $0)
            }
        case .vectorize:
            DataCatalogView(product, title: "Indexes", catalog: services.vectorizeIndexes) {
                VectorizeIndexRow(index: $0)
            } detail: {
                VectorizeIndexView(index: $0)
            }
        case .hyperdrive:
            DataCatalogView(product, title: "Configurations", catalog: services.hyperdriveConfigs) {
                HyperdriveConfigRow(config: $0)
            } detail: {
                HyperdriveConfigView(config: $0)
            }
        }
    }
}

/// The list of one product's resources.
private struct DataCatalogView<Item: Identifiable & Sendable, Row: View, Detail: View>: View where Item.ID: Sendable {
    let product: DataProduct
    let title: LocalizedStringResource
    let catalog: AccountCatalog<Item>
    @ViewBuilder let row: (Item) -> Row
    @ViewBuilder let detail: (Item) -> Detail

    init(
        _ product: DataProduct,
        title: LocalizedStringResource,
        catalog: AccountCatalog<Item>,
        @ViewBuilder row: @escaping (Item) -> Row,
        @ViewBuilder detail: @escaping (Item) -> Detail
    ) {
        self.product = product
        self.title = title
        self.catalog = catalog
        self.row = row
        self.detail = detail
    }

    var body: some View {
        List {
            Section {
                Text(product.subtitle)
                    .footnoteStyle()
            }

            if catalog.items.isEmpty == false {
                Section {
                    ForEach(catalog.items) { item in
                        NavigationLink {
                            detail(item)
                        } label: {
                            row(item)
                        }
                    }
                } header: {
                    Text(title)
                }
            } else if catalog.isRefreshing {
                Section {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                }
            } else {
                MessageSection(message: catalog.statusMessage)
            }
        }
        .navigationTitle(Text(product.title))
        .navigationBarTitleDisplayMode(.inline)
        .task { await catalog.refresh() }
        .refreshable { await catalog.refresh(force: true) }
    }
}
