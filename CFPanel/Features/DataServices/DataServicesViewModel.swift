import Foundation
import Observation

/// Read access to account-level storage and data products, and KV editing.
@Observable
final class DataServicesViewModel {
    let kvNamespaces: AccountCatalog<KVNamespace>
    let r2Buckets: AccountCatalog<R2Bucket>
    let d1Databases: AccountCatalog<D1Database>
    let queues: AccountCatalog<CloudflareQueue>
    let vectorizeIndexes: AccountCatalog<VectorizeIndex>
    let hyperdriveConfigs: AccountCatalog<HyperdriveConfig>

    @ObservationIgnored private let workspace: Workspace

    init(workspace: Workspace) {
        self.workspace = workspace
        kvNamespaces = AccountCatalog(workspace: workspace, emptyMessage: "No KV namespaces found.") {
            try await $0.listKVNamespaces(accountID: $1).sorted {
                $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
        }
        r2Buckets = AccountCatalog(workspace: workspace, emptyMessage: "No R2 buckets found.") {
            try await $0.listR2Buckets(accountID: $1).sorted(byNewest: \.creationDate)
        }
        d1Databases = AccountCatalog(workspace: workspace, emptyMessage: "No D1 databases found.") {
            try await $0.listD1Databases(accountID: $1).sorted(byNewest: \.createdAt)
        }
        queues = AccountCatalog(workspace: workspace, emptyMessage: "No Queues found.") {
            try await $0.listQueues(accountID: $1).sorted(byNewest: { $0.modifiedOn ?? $0.createdOn })
        }
        vectorizeIndexes = AccountCatalog(workspace: workspace, emptyMessage: "No Vectorize indexes found.") {
            try await $0.listVectorizeIndexes(accountID: $1).sorted(byNewest: { $0.modifiedOn ?? $0.createdOn })
        }
        hyperdriveConfigs = AccountCatalog(
            workspace: workspace,
            emptyMessage: "No Hyperdrive configurations found."
        ) {
            try await $0.listHyperdriveConfigs(accountID: $1).sorted(byNewest: { $0.modifiedOn ?? $0.createdOn })
        }
    }

    // MARK: - Details

    func loadBucket(_ bucket: R2Bucket) async throws -> R2Bucket {
        try await workspace.api.fetchR2Bucket(accountID: workspace.requireAccountID(), bucketName: bucket.name)
    }

    func loadDatabase(_ database: D1Database) async throws -> D1Database {
        try await workspace.api.fetchD1Database(accountID: workspace.requireAccountID(), databaseID: database.id)
    }

    func loadQueue(_ queue: CloudflareQueue) async throws -> CloudflareQueue {
        try await workspace.api.fetchQueue(accountID: workspace.requireAccountID(), queueID: queue.id)
    }

    func loadIndex(_ index: VectorizeIndex) async throws -> VectorizeIndex {
        try await workspace.api.fetchVectorizeIndex(accountID: workspace.requireAccountID(), indexName: index.name)
    }

    func loadMetadataIndexes(of index: VectorizeIndex) async throws -> [VectorizeMetadataIndex] {
        try await workspace.api.listVectorizeMetadataIndexes(
            accountID: workspace.requireAccountID(),
            indexName: index.name
        )
    }

    func loadConfig(_ config: HyperdriveConfig) async throws -> HyperdriveConfig {
        try await workspace.api.fetchHyperdriveConfig(accountID: workspace.requireAccountID(), configID: config.id)
    }

    // MARK: - KV

    func loadKeys(in namespace: KVNamespace, cursor: String? = nil) async throws -> KVKeyPage {
        try await workspace.api.listKVKeys(
            accountID: workspace.requireAccountID(),
            namespaceID: namespace.id,
            cursor: cursor
        )
    }

    func loadValue(of key: String, in namespace: KVNamespace) async throws -> KVValueSnapshot {
        try await workspace.api.fetchKVValue(
            accountID: workspace.requireAccountID(),
            namespaceID: namespace.id,
            key: key
        )
    }

    func save(_ write: KVWrite, in namespace: KVNamespace) async throws {
        try await workspace.api.writeKVValue(
            accountID: workspace.requireAccountID(),
            namespaceID: namespace.id,
            key: write.key,
            value: write.value,
            metadata: write.metadata,
            expiration: write.expiration
        )
    }

    func delete(key: String, in namespace: KVNamespace) async throws {
        try await DangerousActionAuthorizer.authorize(reason: "Confirm deletion of KV key \(key).")
        try await workspace.api.deleteKVValue(
            accountID: workspace.requireAccountID(),
            namespaceID: namespace.id,
            key: key
        )
    }

    func bulkWrite(_ entries: [KVBulkWriteEntry], in namespace: KVNamespace) async throws -> KVBulkResult {
        try await workspace.api.bulkWriteKVValues(
            accountID: workspace.requireAccountID(),
            namespaceID: namespace.id,
            entries: entries
        )
    }

    func bulkDelete(_ keys: [String], in namespace: KVNamespace) async throws -> KVBulkResult {
        try await DangerousActionAuthorizer.authorize(reason: "Confirm bulk deletion of \(keys.count) KV keys.")
        return try await workspace.api.bulkDeleteKVValues(
            accountID: workspace.requireAccountID(),
            namespaceID: namespace.id,
            keys: keys
        )
    }
}
